extends Node3D
## Headless acceptance suite for M2-3: Pride Neutral Edicts (12 cards, exclusive pool,
## runtime mechanics, Pom scaling, PRIDE door wiring, and snapshot persistence).

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const ENEMY_SCENE := preload("res://actors/enemy/enemy.tscn")
const SLOTH_STAGE := preload("res://maps/realms/sloth_1.tscn")
const SLOTH_PULSE := preload("res://buffs/resources/sloth/sloth_pulse.tres")
const FEAR_PULSE := preload("res://buffs/resources/fear/fear_pulse.tres")
const WRATH_PULSE := preload("res://buffs/resources/wrath/wrath_pulse.tres")
const SORROW_PULSE := preload("res://buffs/resources/sorrow/sorrow_pulse.tres")
const SLOTH_GUN := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")
const WRATH_BLADE := preload("res://buffs/resources/wrath/wrath_blade_sweep.tres")
const SLOTH_ETERNAL := preload("res://buffs/resources/sloth/sloth_eternal.tres")
const DUAL_SLUMBER_MAGMA := preload("res://buffs/resources/dual/slumber_magma.tres")
const INSPECTOR_SCENE := preload("res://ui/codex/build_inspector.tscn")

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL: %s%s" % [label, "" if detail.is_empty() else " (%s)" % detail])


func _frames(count: int = 2) -> void:
	for _i in count:
		await get_tree().physics_frame


func _pride_card(id: String, rarity: int = BoonData.Rarity.COMMON) -> BoonData:
	for card in BoonCatalog.pride_all():
		if card.id == id:
			return PrideEffect.with_rarity(card, rarity)
	return null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	get_tree().create_timer(90.0, true).timeout.connect(func() -> void:
		push_error("PRIDE EDICTS TEST TIMED OUT")
		get_tree().quit(2))
	await get_tree().process_frame
	get_tree().current_scene = null
	await _frames(2)

	await _test_enum_and_catalog()
	await _test_exclusive_pool_and_neutrality()
	await _test_stat_edicts_and_pom()
	await _test_momentum_and_flow_cadence()
	await _test_precision_salvage()
	await _test_efficient_recovery()
	await _test_flawless_and_ledger_with_pride_door_e2e()

	print("PRIDE EDICTS TEST: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_enum_and_catalog() -> void:
	_check("BoonData.Sin preserves 0..3 and locks PRIDE=4, RIFT=5",
		int(BoonData.Sin.SLOTH) == 0 and int(BoonData.Sin.FEAR) == 1
		and int(BoonData.Sin.WRATH) == 2 and int(BoonData.Sin.SORROW) == 3
		and int(BoonData.Sin.PRIDE) == 4 and int(BoonData.Sin.RIFT) == 5)
	var all_cards := BoonCatalog.all()
	var pride_cards := BoonCatalog.pride_all()
	var legacy_count := 0
	for card in all_cards:
		if card.sin != BoonData.Sin.PRIDE:
			legacy_count += 1
	_check("58 legacy cards (incl. 4 PULSE) load intact alongside 12 Pride edicts",
		legacy_count == 58 and pride_cards.size() == 12 and all_cards.size() == 70,
		"legacy=%d pride=%d total=%d" % [legacy_count, pride_cards.size(), all_cards.size()])

	var expected_ids := [
		"pride_swift_stride", "pride_cadence_leap", "pride_instant_mag", "pride_overclock_trigger",
		"pride_blade_cyclone", "pride_hyper_conduit", "pride_momentum_verdict", "pride_flow_cadence",
		"pride_precision_salvage", "pride_flawless_bounty", "pride_frugal_ledger", "pride_efficient_recovery",
	]
	var seen: Dictionary = {}
	var all_valid := true
	for card in pride_cards:
		seen[card.id] = true
		if card.sin != BoonData.Sin.PRIDE or card.core or card.slot != BoonData.Slot.OTHER:
			all_valid = false
		if card.name.is_empty() or card.description.is_empty() or card.script_hook != PrideEffect:
			all_valid = false
		if BoonIdentity.identity(card) != "皇冠律令" or BoonIdentity.icon(card) == null:
			all_valid = false
	for eid in expected_ids:
		if not seen.has(eid):
			all_valid = false
	_check("All 12 Pride cards have Sin.PRIDE, core=false, slot=OTHER, icon, identity, and PrideEffect hook", all_valid)

	# Verify rarity duplication does not mutate authored .tres resource.
	var base := pride_cards[0]
	var orig_rarity := base.rarity
	var epic := PrideEffect.with_rarity(base, BoonData.Rarity.EPIC)
	_check("PrideEffect.with_rarity returns non-mutating Epic variant",
		base.rarity == orig_rarity and epic.rarity == BoonData.Rarity.EPIC and epic != base)


func _test_exclusive_pool_and_neutrality() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	await _frames(1)
	var manager := player.boons
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261207

	# 1. Normal 4-sin pool must NEVER leak PRIDE or RIFT.
	var leaked := false
	for i in 40:
		var normal := BoonOffers.pick(manager, rng, 3, -1, [], i < 8)
		for card in normal:
			if BoonData.is_neutral_sin(card.sin):
				leaked = true
	for sin_i in 4:
		var filtered := BoonOffers.pick(manager, rng, 3, sin_i)
		for card in filtered:
			if BoonData.is_neutral_sin(card.sin):
				leaked = true
	_check("Normal four-sin BoonOffers.pick never mixes in PRIDE or RIFT", not leaked)

	# 2. pick_pride returns 3 distinct neutral cards, honors owned_ids and reroll novelty.
	var draw1 := BoonOffers.pick_pride(rng, [], 3)
	var ids1: Array[String] = []
	var valid_draw := draw1.size() == 3
	for card in draw1:
		if card.sin != BoonData.Sin.PRIDE or card.core or card.slot != BoonData.Slot.OTHER or ids1.has(card.id):
			valid_draw = false
		ids1.append(card.id)
	_check("pick_pride returns 3 distinct neutral Pride cards (core=false, slot=OTHER)", valid_draw)

	var reroll := BoonOffers.pick_pride(rng, [], 3, ids1)
	var overlap := false
	for card in reroll:
		if ids1.has(card.id):
			overlap = true
	_check("pick_pride reroll avoids repeating previous 3 cards when pool permits", reroll.size() == 3 and not overlap)

	var draw_excl := BoonOffers.pick_pride(rng, ids1, 3)
	var owned_leaked := false
	for card in draw_excl:
		if ids1.has(card.id):
			owned_leaked = true
	_check("pick_pride excludes already-owned IDs", draw_excl.size() == 3 and not owned_leaked)

	var all_ids: Array[String] = []
	for c in BoonCatalog.pride_all():
		all_ids.append(c.id)
	_check("pick_pride returns [] when all 12 Pride cards are owned", BoonOffers.pick_pride(rng, all_ids, 3).is_empty())

	# 3. Neutral equip: works with 0 core boons, never occupies core slots, never interferes with dual/legendary rules.
	var p1 := _pride_card("pride_swift_stride", BoonData.Rarity.COMMON)
	var p2 := _pride_card("pride_cadence_leap", BoonData.Rarity.EPIC)
	_check("Pride edicts can be equipped without any core sin boon",
		manager.can_equip(p1) and manager.equip(p1) and manager.can_equip(p2) and manager.equip(p2))
	var cores_empty := true
	for slot_idx in BoonData.CORE_SLOTS:
		if manager.slots[slot_idx].data != null:
			cores_empty = false
	_check("Equipping Pride edicts never occupies GUN/BLADE/DASH/PULSE core slots", cores_empty)

	manager.equip(SLOTH_GUN)
	_check("Pride edicts do not falsely satisfy four-sin legendary trait count", not manager.can_equip(SLOTH_ETERNAL))
	manager.equip(WRATH_BLADE)
	_check("Pride edicts do not block four-sin Dual boon unlock eligibility", manager.can_equip(DUAL_SLUMBER_MAGMA))

	# 4. BuildInspector cleanly renders Pride edicts separate from 4 core slots.
	var inspector := INSPECTOR_SCENE.instantiate() as BuildInspector
	inspector.player = player
	add_child(inspector)
	inspector.try_open()
	await _frames(1)
	var snap: Dictionary = inspector.snapshot()
	_check("BuildInspector opens cleanly with Pride edicts and preserves 4 core slots",
		snap.slots.size() == 4 and manager.traits.size() == 2)
	inspector.close(true)
	inspector.queue_free()

	player.queue_free()
	await _frames(1)


func _test_stat_edicts_and_pom() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	await _frames(1)
	var m := player.boons
	var stats := player.stats

	# 1. Swift Stride (Common / Rare / Epic + Pom scaling)
	m.equip(_pride_card("pride_swift_stride", BoonData.Rarity.COMMON))
	_check("疾步律令 Common grants +15% move speed", is_equal_approx(stats.get_value(Stats.MOVE_SPEED), 1.15))
	var lv2 := m.upgrade_boon("pride_swift_stride", 1)
	_check("疾步律令 Pom Lv.2 scales positive move speed (+15% * 1.4 = +21%)",
		lv2 == 2 and is_equal_approx(stats.get_value(Stats.MOVE_SPEED), 1.21),
		"got=%.4f" % stats.get_value(Stats.MOVE_SPEED))
	m.remove("pride_swift_stride")
	m.equip(_pride_card("pride_swift_stride", BoonData.Rarity.EPIC))
	_check("疾步律令 Epic grants +30% move speed", is_equal_approx(stats.get_value(Stats.MOVE_SPEED), 1.30))
	m.remove("pride_swift_stride")

	# 2. Cadence Leap (Dash charges +1 / Epic +2)
	var base_dash := player.dash.max_charges
	m.equip(_pride_card("pride_cadence_leap", BoonData.Rarity.COMMON))
	_check("连跃节拍 Common grants +1 max dash charge", player.dash.max_charges == base_dash + 1)
	m.remove("pride_cadence_leap")
	_check("Removing 连跃节拍 restores base dash charges", player.dash.max_charges == base_dash)
	m.equip(_pride_card("pride_cadence_leap", BoonData.Rarity.EPIC))
	_check("连跃节拍 Epic grants +2 max dash charges", player.dash.max_charges == base_dash + 2)
	_check("连跃节拍 discrete dash charges are not Pom-upgraded", not m.is_boon_upgradeable(m.get_boon("pride_cadence_leap")))
	m.remove("pride_cadence_leap")

	# 3. Instant Mag / Overclock Trigger (primary firearm only!) / Blade Cyclone
	m.equip(_pride_card("pride_instant_mag", BoonData.Rarity.RARE))
	_check("瞬换弹匣 Rare grants +50% reload speed", is_equal_approx(stats.get_value(Stats.RELOAD_SPEED), 1.50))
	var base_melee_t := player.melee._scaled(1.0)
	var base_gun_rate := player.weapon._effective_fire_rate()
	m.equip(_pride_card("pride_overclock_trigger", BoonData.Rarity.COMMON))
	_check("超频扳机 Common boosts primary weapon fire rate by +15% without accelerating MeleeWeapon",
		is_equal_approx(player.weapon._effective_fire_rate(), base_gun_rate * 1.15)
		and is_equal_approx(player.melee._scaled(1.0), base_melee_t),
		"gun=%.4f melee=%.4f" % [player.weapon._effective_fire_rate(), player.melee._scaled(1.0)])
	m.remove("pride_overclock_trigger")
	m.equip(_pride_card("pride_overclock_trigger", BoonData.Rarity.EPIC))
	_check("超频扳机 Epic grants +30% primary fire rate", is_equal_approx(stats.get_value(Stats.PRIMARY_FIRE_RATE), 1.30))
	m.equip(_pride_card("pride_blade_cyclone", BoonData.Rarity.RARE))
	_check("利刃回旋 Rare grants +35% melee speed", is_equal_approx(stats.get_value(Stats.MELEE_SPEED), 1.35))

	# 4. Hyper Conduit (PULSE cooldown -22% / -32% / -42% on actual cast for all 4 sins, never Pom-scaled)
	m.equip(_pride_card("pride_hyper_conduit", BoonData.Rarity.COMMON))
	_check("极速传导 cooldown reduction is protected from Pom scaling",
		not m.is_boon_upgradeable(m.get_boon("pride_hyper_conduit")))
	var pulse_cases := [
		[SLOTH_PULSE, 9.0 * 0.78],
		[FEAR_PULSE, 7.0 * 0.78],
		[WRATH_PULSE, 8.0 * 0.78],
		[SORROW_PULSE, 7.5 * 0.78],
	]
	var all_cast_cds_ok := true
	for pair in pulse_cases:
		var pcard: BoonData = pair[0]
		var expected_cd: float = pair[1]
		m.equip(pcard)
		var casted := m.try_cast_pulse(Vector3(0, 1.4, 0), Vector3.FORWARD)
		if not casted or not is_equal_approx(m.pulse_cooldown_duration, expected_cd):
			all_cast_cds_ok = false
	_check("极速传导 Common scales actual cast cooldown across all 4 sin PULSE cards (7.02/5.46/6.24/5.85s)", all_cast_cds_ok)
	m.equip(SLOTH_PULSE)
	var base_cd := float(SLOTH_PULSE.parameters.get("cooldown", 9.0))
	m.remove("pride_hyper_conduit")
	m.equip(_pride_card("pride_hyper_conduit", BoonData.Rarity.EPIC))
	_check("极速传导 Epic reduces PULSE cooldown by 42%",
		is_equal_approx(m.pulse_cooldown_max(), base_cd * 0.58))

	player.queue_free()
	await _frames(1)


func _test_momentum_and_flow_cadence() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	await _frames(1)
	var m := player.boons
	var stats := player.stats

	# Momentum Verdict: +30% move speed * 80% = +24% all damage.
	m.equip(_pride_card("pride_momentum_verdict", BoonData.Rarity.COMMON))
	_check("动量裁决 yields 1.0x damage when no extra move speed", is_equal_approx(stats.get_value(Stats.DAMAGE), 1.0))
	m.equip(_pride_card("pride_swift_stride", BoonData.Rarity.EPIC))
	_check("动量裁决 dynamically converts +30% speed into +24% all damage",
		is_equal_approx(stats.get_value(Stats.DAMAGE), 1.24),
		"got=%.4f" % stats.get_value(Stats.DAMAGE))

	# Pom upgrade on Momentum Verdict immediately refreshes Stats.DAMAGE (+30% * 1.12 = +33.6%).
	m.upgrade_boon("pride_momentum_verdict", 1)
	_check("动量裁决 Pom Lv.2 refreshes converted damage immediately",
		is_equal_approx(stats.get_value(Stats.DAMAGE), 1.0 + 0.30 * (0.80 * 1.40)),
		"got=%.4f" % stats.get_value(Stats.DAMAGE))
	m.remove("pride_swift_stride")
	m.remove("pride_momentum_verdict")
	_check("Removing 动量裁决 cleans up damage multiplier", is_equal_approx(stats.get_value(Stats.DAMAGE), 1.0))

	# Flow Cadence: kill -> 3.5s +20% speed & -40% recoil; refresh on kill; decays after 3.5s.
	m.equip(_pride_card("pride_flow_cadence", BoonData.Rarity.COMMON))
	m.equip(_pride_card("pride_momentum_verdict", BoonData.Rarity.COMMON))
	var dummy_enemy := Node3D.new()
	add_child(dummy_enemy)
	Events.enemy_killed.emit(dummy_enemy)
	_check("连贯节奏 triggers +20% move speed & -40% recoil on kill and feeds 动量裁决",
		is_equal_approx(stats.get_value(Stats.MOVE_SPEED), 1.20)
		and is_equal_approx(stats.get_value(Stats.RECOIL_SCALE), 0.60)
		and is_equal_approx(stats.get_value(Stats.DAMAGE), 1.16)
		and is_equal_approx(m.modifier_remaining(PrideEffect.FLOW_SOURCE), 3.5),
		"spd=%.3f rec=%.3f dmg=%.3f" % [stats.get_value(Stats.MOVE_SPEED), stats.get_value(Stats.RECOIL_SCALE), stats.get_value(Stats.DAMAGE)])

	# Advance 2.5s, kill again to verify timer refreshes back to 3.5s.
	m._physics_process(2.5)
	_check("连贯节奏 stays active at 2.5s", m.modifier_remaining(PrideEffect.FLOW_SOURCE) > 0.9)
	Events.enemy_killed.emit(dummy_enemy)
	_check("连贯节奏 refreshes timer to 3.5s on subsequent kill",
		is_equal_approx(m.modifier_remaining(PrideEffect.FLOW_SOURCE), 3.5))

	# Advance 3.6s -> expires cleanly and Momentum Verdict drops back to 1.0.
	m._physics_process(3.6)
	_check("连贯节奏 expires cleanly after 3.5s and restores base stats",
		is_equal_approx(stats.get_value(Stats.MOVE_SPEED), 1.0)
		and is_equal_approx(stats.get_value(Stats.RECOIL_SCALE), 1.0)
		and is_equal_approx(stats.get_value(Stats.DAMAGE), 1.0))

	dummy_enemy.queue_free()
	player.queue_free()
	await _frames(1)


func _test_precision_salvage() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.global_position = Vector3.ZERO
	await _frames(1)
	var m := player.boons
	m.equip(_pride_card("pride_precision_salvage", BoonData.Rarity.COMMON))

	var enemy := ENEMY_SCENE.instantiate() as Enemy
	add_child(enemy)
	enemy.set_physics_process(false)
	enemy.global_position = Vector3(0.0, 0.0, -10.0)
	Events.enemy_registered.emit(enemy)
	await _frames(1)

	# Empty half the pistol mag (8 -> 2).
	player.weapon.ammo = 2
	var cap := player.weapon.magazine_capacity()
	var expected_add := maxi(1, ceili(float(cap) * 0.40))

	# Spawn enemy projectile near player while NOT dashing -> must NOT refill.
	var p_nodash := Projectile.spawn(self, Vector3(0.6, 1.0, 0.0), Vector3.BACK, enemy, 10.0, 10.0, [])
	p_nodash.set_physics_process(false)
	m._physics_process(0.016)
	_check("精准回收 does not trigger when player is not dashing", player.weapon.ammo == 2)
	p_nodash.free()

	# Start dash and graze projectile -> immediately refills 40% magazine once per projectile.
	player.dash._dash_left = 0.18
	var p_dash := Projectile.spawn(self, Vector3(0.7, 1.0, 0.0), Vector3.BACK, enemy, 10.0, 10.0, [])
	p_dash.set_physics_process(false)
	m._physics_process(0.016)
	_check("精准回收 refills 40% magazine on dash graze",
		player.weapon.ammo == mini(cap, 2 + expected_add),
		"ammo=%d expected=%d" % [player.weapon.ammo, mini(cap, 2 + expected_add)])
	var after_first := player.weapon.ammo
	m._physics_process(0.016)
	_check("精准回收 does not double-trigger on the same projectile", player.weapon.ammo == after_first)
	p_dash.free()

	# Real Projectile._physics_process entering 1.8m and hitting max_distance (queue_free) on its final frame during dash still triggers salvage.
	player.weapon.ammo = 1
	player.dash._dash_left = 0.18
	var p_last := Projectile.spawn(self, Vector3(2.2, 1.0, 0.0), Vector3.LEFT, enemy, 10.0, 30.0, [])
	p_last.max_distance = 1.0
	await _frames(4)
	_check("精准回收 catches a real Projectile entering 1.8m and expiring on max_distance during dash",
		player.weapon.ammo == mini(cap, 1 + expected_add),
		"ammo=%d" % player.weapon.ammo)

	# Real final-physics-frame dash boundary: dash finishes on the exact tick the projectile enters 1.70m and expires on max_distance.
	player.weapon.ammo = 1
	player.dash._dash_left = 0.005
	var p_boundary := Projectile.spawn(self, Vector3(2.2, 1.0, 0.0), Vector3.LEFT, enemy, 10.0, 30.0, [])
	p_boundary.max_distance = 0.5
	await _frames(2)
	_check("精准回收 catches graze on the exact final physics frame of dash when projectile expires at 1.70m",
		player.weapon.ammo == mini(cap, 1 + expected_add),
		"ammo=%d" % player.weapon.ammo)

	# After dash finishes (next physics frame), a newly spawned close projectile MUST NOT trigger salvage.
	await _frames(1)
	player.weapon.ammo = 1
	var p_post := Projectile.spawn(self, Vector3(0.6, 1.0, 0.0), Vector3.BACK, enemy, 10.0, 10.0, [])
	p_post.set_physics_process(false)
	m._physics_process(0.016)
	_check("精准回收 never triggers on frames after dash has ended", player.weapon.ammo == 1, "ammo=%d" % player.weapon.ammo)

	p_post.free()
	enemy.queue_free()
	player.queue_free()
	await _frames(1)


func _test_efficient_recovery() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	await _frames(1)
	var m := player.boons
	m.equip(_pride_card("pride_efficient_recovery", BoonData.Rarity.COMMON))

	var enemy := ENEMY_SCENE.instantiate() as Enemy
	add_child(enemy)
	enemy.set_physics_process(false)
	enemy.health.max_health = 500.0
	enemy.health.health = 500.0
	Events.enemy_registered.emit(enemy)
	await _frames(1)

	# Player takes 40 HP damage -> 100 -> 60; 30% rally pool = 12 HP (strictly <= 40 lost).
	player.health.shield_points = 0.0
	player.health.apply_damage(40.0, Hitbox.BodyPart.BODY, enemy, {"ignore_hurt_grace": true})
	_check("Player lost 40 HP to seed 高效复原 rally pool", is_equal_approx(player.health.health, 60.0))

	# Deal 50 damage within 2s -> recovers exactly 12 HP (capped at 30% of lost HP, <= lost HP).
	m.apply_damage(enemy, 50.0, {"source": player})
	_check("高效复原 heals 30% of lost HP (12) on damage within 2s and never exceeds lost HP",
		is_equal_approx(player.health.health, 72.0),
		"hp=%.2f" % player.health.health)

	# Another hit while rally pool is depleted heals 0.
	m.apply_damage(enemy, 50.0, {"source": player})
	_check("高效复原 stops healing once rally pool is exhausted", is_equal_approx(player.health.health, 72.0))

	# Take another 20 damage (72 -> 52), wait 2.1s (> 2s window), then deal damage -> heals 0.
	player.health.apply_damage(20.0, Hitbox.BodyPart.BODY, enemy, {"ignore_hurt_grace": true})
	m._physics_process(2.1)
	m.apply_damage(enemy, 50.0, {"source": player})
	_check("高效复原 expires after 2s window and heals 0", is_equal_approx(player.health.health, 52.0))

	# Per-hit independent expiration: 40 dmg at t=0 (12 HP), 10 dmg at t=1.9s (3 HP); at t=2.1s only 3 HP remains!
	player.health.health = 100.0
	player.health.apply_damage(40.0, Hitbox.BodyPart.BODY, enemy, {"ignore_hurt_grace": true})
	m._physics_process(1.9)
	player.health.apply_damage(10.0, Hitbox.BodyPart.BODY, enemy)
	m._physics_process(0.2)
	m.apply_damage(enemy, 50.0, {"source": player})
	_check("高效复原 expires earlier hit independently when a later hit arrives at 1.9s (heals only 3 HP)",
		is_equal_approx(player.health.health, 53.0),
		"hp=%.2f" % player.health.health)

	enemy.queue_free()
	player.queue_free()
	await _frames(1)


func _test_flawless_and_ledger_with_pride_door_e2e() -> void:
	var prev_path := MetaProgression.override_path
	MetaProgression.override_path = "user://pride_edicts_test_%d.json" % OS.get_process_id()
	MetaProgression.load_save()
	RunDirector.reset_run()
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(4242, false)
	RunDirector.room_index = RunDirector.ROOM_BRANCH
	RunDirector.entry_reward_claimed = true

	# 1. Equip Flawless Bounty + Frugal Ledger (Rare: +35 dust) and enter branch room with PRIDE door reward.
	var flawless := _pride_card("pride_flawless_bounty", BoonData.Rarity.COMMON)
	var ledger := _pride_card("pride_frugal_ledger", BoonData.Rarity.RARE)
	RunDirector.boons = [flawless, ledger]
	RunDirector.boon_levels = {"pride_flawless_bounty": 1, "pride_frugal_ledger": 1}
	RunDirector.boon_rarities = {
		"pride_flawless_bounty": int(BoonData.Rarity.COMMON),
		"pride_frugal_ledger": int(BoonData.Rarity.RARE),
	}
	RunDirector.current_room_reward = int(DoorRewardMarker.Reward.PRIDE)
	RunDirector._reward_bound_floor = 0
	RunDirector._reward_bound_room = RunDirector.ROOM_BRANCH

	var dust_before_enter := RunDirector.mind_dust
	RunDirector.install_stage(SLOTH_STAGE)
	await _frames(4)
	var stage := RunDirector.current_stage as RealmStage
	stage.player.set_physics_process(false)

	_check("节流核算 Rare grants +35 Mind Dust automatically on entering new room",
		RunDirector.mind_dust == dust_before_enter + 35,
		"before=%d after=%d" % [dust_before_enter, RunDirector.mind_dust])

	# Clear stage without taking damage -> Flawless Bounty grants +45 dust & +10 max HP (plus +30 room clear dust).
	var max_hp_before := stage.player.health.max_health
	var dust_before_clear := RunDirector.mind_dust
	await _clear_stage(stage)
	_check("无瑕奖赏 grants +45 Mind Dust (on top of +30 room clear) and +10 max HP on flawless clear",
		RunDirector.mind_dust == dust_before_clear + RunDirector.DUST_ROOM_CLEAR + 45
		and is_equal_approx(stage.player.health.max_health, max_hp_before + 10.0)
		and is_equal_approx(RunDirector.bonus_max_health, 10.0),
		"dust=%d max_hp=%.1f bonus=%.1f" % [RunDirector.mind_dust - dust_before_clear, stage.player.health.max_health, RunDirector.bonus_max_health])

	# Claim PRIDE orb (F key) -> opens BoonPicker with 3 distinct Pride cards (excluding already owned), platinum styling & quote.
	stage.claim_talent()
	await _frames(2)
	var picker := stage.selection as BoonPicker
	var offer_ok := is_instance_valid(picker) and picker._offered.size() == 3
	var first_ids: Array[String] = []
	if offer_ok:
		for c in picker._offered:
			if c.sin != BoonData.Sin.PRIDE or c.core or c.slot != BoonData.Slot.OTHER:
				offer_ok = false
			if c.id == "pride_flawless_bounty" or c.id == "pride_frugal_ledger" or first_ids.has(c.id):
				offer_ok = false
			first_ids.append(c.id)
	_check("PRIDE door F-claim opens BoonPicker with 3 distinct unowned Pride cards and visible Pride quote",
		offer_ok and is_instance_valid(picker._pride_quote) and picker._pride_quote.visible and not picker._pride_quote.text.is_empty())

	# Test R reroll on PRIDE picker keeps Pride pool and avoids repeats.
	stage.rerolls_remaining = 2
	stage._reroll_reward()
	await _frames(1)
	var reroll_ok := picker._offered.size() == 3
	for c in picker._offered:
		if c.sin != BoonData.Sin.PRIDE or first_ids.has(c.id):
			reroll_ok = false
	_check("PRIDE picker reroll draws 3 fresh Pride cards without leaking four-sin cards", reroll_ok)

	# Choose offered card -> equips into traits (4 core slots stay empty) and unlocks exit doors.
	var picked_card: BoonData = picker._offered[0]
	picker._choose(picked_card)
	await _frames(2)
	_check("Choosing Pride card equips it without occupying core slots and unlocks exits",
		stage.player.boons.has(picked_card.id) and stage.exit_ready
		and stage.player.boons.slots[BoonData.Slot.GUN].data == null
		and stage.player.boons.slots[BoonData.Slot.PULSE].data == null)

	# Advance to next room -> verify no double-counting of Flawless +10 max HP, Ledger pays again, AND damaged clear grants NO flawless bounty.
	RunDirector.capture_player(stage.player)
	RunDirector.advance_room()
	var snap := RunDirector._active_run_snapshot()
	var restored = load("res://autoload/run_director.gd").new()
	add_child(restored)
	_check("Snapshot preserves Pride rolled rarities and bonus_max_health",
		restored.restore_snapshot(snap)
		and int(restored.boon_rarities.get("pride_frugal_ledger", -1)) == int(BoonData.Rarity.RARE)
		and is_equal_approx(restored.bonus_max_health, 10.0))
	var bad_snap := snap.duplicate(true)
	bad_snap["boon_rarities"] = {"missing_boon": 2}
	_check("MetaProgression rejects snapshot with boon_rarities referencing unowned boon",
		not MetaProgression.save_active_run(bad_snap))
	restored.queue_free()

	var dust_before_room2 := RunDirector.mind_dust
	RunDirector.install_stage(SLOTH_STAGE)
	await _frames(4)
	var stage2 := RunDirector.current_stage as RealmStage
	stage2.player.set_physics_process(false)
	_check("Room 2 carries Flawless +10 max HP without double-counting and triggers 节流核算 (+35 dust)",
		is_equal_approx(stage2.player.health.max_health, max_hp_before + 10.0)
		and RunDirector.mind_dust == dust_before_room2 + 35,
		"max_hp=%.1f dust_delta=%d" % [stage2.player.health.max_health, RunDirector.mind_dust - dust_before_room2])

	# Take real HP damage in Room 2 before clearing -> Flawless Bounty MUST NOT trigger!
	stage2.player.health.shield_points = 0.0
	stage2.player.health.apply_damage(15.0, Hitbox.BodyPart.BODY, stage2.enemies[0] if not stage2.enemies.is_empty() else stage2)
	var dust_before_dmg_clear := RunDirector.mind_dust
	await _clear_stage(stage2)
	_check("无瑕奖赏 does NOT trigger when player took HP damage in the room",
		RunDirector.mind_dust == dust_before_dmg_clear + RunDirector.DUST_ROOM_CLEAR
		and is_equal_approx(stage2.player.health.max_health, max_hp_before + 10.0)
		and is_equal_approx(RunDirector.bonus_max_health, 10.0))

	if is_instance_valid(RunDirector.current_stage):
		RunDirector.current_stage.free()
		RunDirector.current_stage = null
		get_tree().current_scene = null
	RunDirector.reset_run()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(MetaProgression.override_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(MetaProgression.override_path + suffix))
	MetaProgression.override_path = prev_path


func _clear_stage(stage: RealmStage) -> void:
	stage.wave_spawned.connect(func(s: RealmStage, _w: int, _t: int) -> void:
		for actor in s.enemies:
			actor.set_physics_process(false))
	var guard := 0
	while (stage.living_enemies() > 0 or stage.has_pending_waves()) and guard < 16:
		for actor in stage.enemies:
			actor.set_physics_process(false)
			if is_instance_valid(actor) and not actor.health.is_dead():
				actor.health.apply_damage(100000.0, Hitbox.BodyPart.BODY, stage.player, {"true_damage": true})
		await _frames(4)
		guard += 1
