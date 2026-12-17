extends Node3D
## Comprehensive headless verification for 1A (no base shield + Vitals HUD boon shield),
## 2A (Depth 0..3 combat scaling, TTK, and hits-to-kill simulation), and
## 4A (Hades-style boon pool: 4-slot full no-swap lock, resonance fallback,
## 3-god pool cap, and 1.75x owned-sin affinity weighting).

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const PICKER_SCENE := preload("res://ui/boon_picker/boon_picker.tscn")

const SLOTH_GUN := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")
const SLOTH_BLADE := preload("res://buffs/resources/sloth/sloth_blade_cleave.tres")
const SLOTH_DASH := preload("res://buffs/resources/sloth/sloth_dash_ripple.tres")
const SLOTH_PULSE := preload("res://buffs/resources/sloth/sloth_pulse.tres")
const SLOTH_RELOAD := preload("res://buffs/resources/sloth/sloth_reload.tres")

const FEAR_GUN := preload("res://buffs/resources/fear/gaze_pierce.tres")
const FEAR_BLADE := preload("res://buffs/resources/fear/flash_backstab.tres")
const FEAR_DASH := preload("res://buffs/resources/fear/tremor_decoy.tres")
const FEAR_PULSE := preload("res://buffs/resources/fear/fear_pulse.tres")

const WRATH_GUN := preload("res://buffs/resources/wrath/wrath_gun_cannon.tres")
const WRATH_BLADE := preload("res://buffs/resources/wrath/wrath_blade_sweep.tres")
const WRATH_DASH := preload("res://buffs/resources/wrath/wrath_dash_ram.tres")
const WRATH_PULSE := preload("res://buffs/resources/wrath/wrath_pulse.tres")

const SORROW_GUN := preload("res://buffs/resources/sorrow/sorrow_gun_needles.tres")
const SORROW_BLADE := preload("res://buffs/resources/sorrow/sorrow_blade_tide.tres")
const SORROW_MERCY := preload("res://buffs/resources/sorrow/sorrow_mercy.tres")

const PISTOL_DATA := preload("res://weapons/obsidian_pistol/obsidian_pistol.tres")

var _checks := 0
var _failures := 0
var _elapsed := 0.0


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > 60.0:
		push_error("Balance & boon pool test timed out")
		get_tree().quit(1)


func _ready() -> void:
	await get_tree().process_frame
	await _test_1a_no_base_shield_and_hud()
	await _test_2a_difficulty_and_lethality_sim()
	await _test_4a_hades_boon_pool()
	await get_tree().process_frame
	OS.delay_msec(120)
	await get_tree().process_frame
	print("BALANCE & BOON POOL: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(label: String, passed: bool, detail: String = "") -> void:
	_checks += 1
	if not passed:
		_failures += 1
	var suffix := "" if detail.is_empty() else " | " + detail
	print(("PASS " if passed else "FAIL ") + label + suffix)


func _make_player() -> Player:
	var p := PLAYER_SCENE.instantiate() as Player
	add_child(p)
	p.set_process(false)
	p.set_physics_process(false)
	p.set_process_unhandled_input(false)
	return p


func _test_1a_no_base_shield_and_hud() -> void:
	print("=== 1A: NO BASE SHIELD + INDEPENDENT BOON SHIELD + VITALS HUD ===")
	var player := _make_player()
	var vitals := Vitals.new()
	vitals.size = Vector2(384.0, 98.0)
	vitals.set_process(false)
	add_child(vitals)
	await get_tree().process_frame

	vitals.setup(player)
	vitals.advance(0.0)

	_check(
		"1A Default player has zero base shield and zero passive regen",
		is_zero_approx(player.health.max_shield)
		and is_zero_approx(player.health.shield_points)
		and is_zero_approx(player.health.shield_regeneration_rate)
		and is_zero_approx(player.health.shield_regeneration_delay),
		"max_sh=%.1f pts=%.1f rate=%.1f" % [player.health.max_shield, player.health.shield_points, player.health.shield_regeneration_rate]
	)
	_check(
		"1A Vitals HUD hides shield groove when no temporary/boon shield is active",
		not vitals.shield_visible and not vitals._shield_groove.visible and is_zero_approx(vitals.shield_amount),
		"vis=%s groove=%s amt=%.1f" % [str(vitals.shield_visible), str(vitals._shield_groove.visible), vitals.shield_amount]
	)

	# Sloth independent reload shield (+35) via BoonManager.grant_shield
	player.boons.equip(SLOTH_GUN)
	player.boons.equip(SLOTH_RELOAD)
	player.boons.grant_shield(35.0)
	vitals.advance(0.0)
	_check(
		"1A Vitals HUD displays boon shield groove & +35 amount when boon shield granted",
		vitals.shield_visible and vitals._shield_groove.visible
		and vitals.shield_source == &"boon"
		and is_equal_approx(vitals.shield_amount, 35.0)
		and is_equal_approx(vitals.shield_fraction, 1.0),
		"vis=%s src=%s amt=%.1f frac=%.2f" % [str(vitals.shield_visible), str(vitals.shield_source), vitals.shield_amount, vitals.shield_fraction]
	)

	# Partial damage absorbed by boon shield updates groove fraction cleanly without touching HP
	var hp_before := player.health.health
	player.health.apply_damage(14.0, Hitbox.BodyPart.BODY, null)
	vitals.advance(0.0)
	_check(
		"1A Partial hit absorbs into boon shield (21/35 left, 0 HP lost) and updates Vitals fraction",
		is_equal_approx(player.health.health, hp_before)
		and is_equal_approx(player.boons.shield_amount, 21.0)
		and is_equal_approx(vitals.shield_fraction, 21.0 / 35.0),
		"hp=%.1f sh=%.1f frac=%.2f" % [player.health.health, player.boons.shield_amount, vitals.shield_fraction]
	)

	# Overflow breaks boon shield and hides shield groove again
	player.health.apply_damage(31.0, Hitbox.BodyPart.BODY, null)
	vitals.advance(0.0)
	_check(
		"1A Breaking boon shield spills 10 damage to HP and re-hides HUD shield groove",
		is_equal_approx(player.health.health, hp_before - 10.0)
		and is_zero_approx(player.boons.shield_amount)
		and not vitals.shield_visible and not vitals._shield_groove.visible,
		"hp=%.1f sh=%.1f vis=%s" % [player.health.health, player.boons.shield_amount, str(vitals.shield_visible)]
	)

	# Sorrow Mercy independent shield regen (+2/s up to 35 cap) still works with accurate cap fraction
	player.boons.clear()
	player.health.health = player.health.max_health
	player.boons.equip(SORROW_GUN)
	player.boons.equip(SORROW_MERCY)
	for _i in 50:
		player.boons._physics_process(0.1)
	vitals.advance(0.0)
	var mercy_mul := player.boons.rarity_multiplier(SORROW_MERCY)
	var mercy_expected_sh := 10.0 * mercy_mul
	var mercy_expected_cap := 35.0 * mercy_mul
	_check(
		"1A Sorrow Mercy regenerates independent shield over 5s with accurate HUD cap fraction",
		is_equal_approx(player.boons.shield_amount, mercy_expected_sh)
		and is_equal_approx(player.boons.shield_peak, mercy_expected_cap)
		and vitals.shield_visible
		and is_equal_approx(vitals.shield_fraction, 10.0 / 35.0),
		"sh=%.2f/%.2f frac=%.3f" % [player.boons.shield_amount, player.boons.shield_peak, vitals.shield_fraction]
	)

	vitals.queue_free()
	player.queue_free()
	await get_tree().process_frame


func _sim_pistol_ttk(target_hp: float, weapon_level: int, stats: Stats) -> float:
	var spec := WeaponCatalog.level_spec("obsidian_pistol", weapon_level)
	var dmg := PISTOL_DATA.damage * spec.damage_mul * stats.get_value(Stats.DAMAGE) * stats.get_value(Stats.PRIMARY_DAMAGE)
	var interval := PISTOL_DATA.fire_interval / maxf(spec.fire_rate_mul * stats.get_value(Stats.FIRE_RATE) * stats.get_value(Stats.PRIMARY_FIRE_RATE), 0.1)
	var mag := maxi(1, ceili(float(PISTOL_DATA.magazine_size) * spec.magazine_mul * stats.get_value(Stats.MAGAZINE_SIZE)))
	var reload := PISTOL_DATA.reload_time_empty / maxf(stats.get_value(Stats.RELOAD_SPEED), 0.1)
	var crit_ev := 1.0 + clampf(stats.get_value(Stats.CRIT_CHANCE), 0.0, 1.0) * (maxf(stats.get_value(Stats.CRIT_MULTIPLIER), 1.0) - 1.0)
	var eff_shot := dmg * crit_ev
	var shots_needed := maxi(1, ceili(target_hp / maxf(eff_shot, 0.01)))
	var reloads := int((shots_needed - 1) / mag)
	return float(shots_needed - 1) * interval + float(reloads) * reload


func _sim_hits_to_kill_player(hit_damage: float, armor: float, boon_shield: float) -> int:
	var p := _make_player()
	if armor > 0.0:
		p.stats.set_modifier(&"sim_armor", {Stats.ARMOR: {"add": armor}})
	if boon_shield > 0.0:
		p.boons.grant_shield(boon_shield)
	var hits := 0
	while not p.health.is_dead() and hits < 50:
		hits += 1
		p.health.apply_damage(hit_damage, Hitbox.BodyPart.BODY, null, {"ignore_hurt_grace": true})
	p.queue_free()
	return hits


func _test_2a_difficulty_and_lethality_sim() -> void:
	print("=== 2A: DIFFICULTY & LETHALITY SIMULATION (DEPTH 0..3) ===")
	var stats_bare := Stats.new()
	add_child(stats_bare)
	var stats_2boon := Stats.new()
	add_child(stats_2boon)
	# Realistic 2-boon early spike: +35% damage, +15% fire rate, +10% crit
	stats_2boon.set_modifier(&"sim_early_boons", {
		Stats.DAMAGE: {"mul": 1.35},
		Stats.FIRE_RATE: {"mul": 1.15},
		Stats.CRIT_CHANCE: {"add": 0.10},
	})
	var stats_late_build := Stats.new()
	add_child(stats_late_build)
	# Realistic Depth-3 build: +75% damage, +25% fire rate, +20% crit
	stats_late_build.set_modifier(&"sim_late_boons", {
		Stats.DAMAGE: {"mul": 1.75},
		Stats.FIRE_RATE: {"mul": 1.25},
		Stats.CRIT_CHANCE: {"add": 0.20},
	})

	# Enemy base regular archetypes: 100 HP trash, 14.0 base medium hit (10..16 typical)
	var d0_hp := 100.0 * RunDirector.hp_scale(0)
	var d3_hp := 100.0 * RunDirector.hp_scale(3)
	var d0_bare_ttk := _sim_pistol_ttk(d0_hp, 1, stats_bare)
	var d0_2boon_ttk := _sim_pistol_ttk(d0_hp, 1, stats_2boon)
	var d3_bare_lv5_ttk := _sim_pistol_ttk(d3_hp, 5, stats_bare)
	var d3_build_lv5_ttk := _sim_pistol_ttk(d3_hp, 5, stats_late_build)

	# Depth 0 room 0 wave clear (5 enemies at 100 base HP -> 600 total HP bare vs +2 boons)
	var d0_room0_count := RealmEncounter.new(0, 0, &"fear").total_enemies()
	var d0_room0_bare_s := _sim_pistol_ttk(d0_hp * float(d0_room0_count), 1, stats_bare)
	var d0_room0_boon_s := _sim_pistol_ttk(d0_hp * float(d0_room0_count), 1, stats_2boon)

	# Enemy hit damage across depths (typical 14 base medium hit; range 10..16 base)
	var d0_light := 10.0 * RunDirector.damage_scale(0)
	var d0_med := 14.0 * RunDirector.damage_scale(0)
	var d0_heavy := 16.0 * RunDirector.damage_scale(0)
	var d2_med := 14.0 * RunDirector.damage_scale(2)
	var d3_light := 10.0 * RunDirector.damage_scale(3)
	var d3_med := 14.0 * RunDirector.damage_scale(3)
	var d3_heavy := 16.0 * RunDirector.damage_scale(3)

	var d0_htk_bare := _sim_hits_to_kill_player(d0_med, 0.0, 0.0)
	var d0_htk_def := _sim_hits_to_kill_player(d0_med, 2.0, 35.0)
	var d2_htk_bare := _sim_hits_to_kill_player(d2_med, 0.0, 0.0)
	var d3_htk_bare := _sim_hits_to_kill_player(d3_med, 0.0, 0.0)
	var d3_htk_def := _sim_hits_to_kill_player(d3_med, 4.0, 35.0)

	print("  Depth 0 (HP x%.2f, DMG x%.2f, TEMPO x%.2f, R0=%d mobs):" % [
		RunDirector.hp_scale(0), RunDirector.damage_scale(0), RunDirector.tempo_scale(0, []), d0_room0_count])
	print("    Trash HP=%.0f | Pistol Lv1 Bare TTK=%.2fs vs +2 Boons=%.2fs | R0 Clear Bare=%.2fs vs +2 Boons=%.2fs" % [
		d0_hp, d0_bare_ttk, d0_2boon_ttk, d0_room0_bare_s, d0_room0_boon_s])
	print("    Enemy Hit (10/14/16 base) = %.1f / %.1f / %.1f | Player HTK Bare(100HP)=%d hits, Armor2+Sh35=%d hits" % [
		d0_light, d0_med, d0_heavy, d0_htk_bare, d0_htk_def])
	print("  Depth 2 (HP x%.2f, DMG x%.2f, TEMPO x%.2f): Med Hit=%.1f | Bare HTK=%d hits" % [
		RunDirector.hp_scale(2), RunDirector.damage_scale(2), RunDirector.tempo_scale(2, []), d2_med, d2_htk_bare])
	print("  Depth 3 (HP x%.2f, DMG x%.2f, TEMPO x%.2f, R1=%d mobs):" % [
		RunDirector.hp_scale(3), RunDirector.damage_scale(3), RunDirector.tempo_scale(3, []),
		RealmEncounter.new(3, 1, &"fear").total_enemies()])
	print("    Trash HP=%.0f | Pistol Lv5 Bare TTK=%.2fs vs Build=%.2fs" % [d3_hp, d3_bare_lv5_ttk, d3_build_lv5_ttk])
	print("    Enemy Hit (10/14/16 base) = %.1f / %.1f / %.1f | Player HTK Bare(100HP)=%d hits, Armor4+Sh35=%d hits" % [
		d3_light, d3_med, d3_heavy, d3_htk_bare, d3_htk_def])

	_check(
		"2A Depth 0 single hit lands in 12..20 danger band (10..16 base -> 12.5..20.0)",
		d0_light >= 12.0 and d0_med >= 15.0 and d0_heavy <= 20.5,
		"d0=[%.1f, %.1f, %.1f]" % [d0_light, d0_med, d0_heavy]
	)
	_check(
		"2A Depth 2-3 medium/heavy hits land in 20..35 danger band",
		d2_med >= 20.0 and d2_med <= 35.0 and d3_light >= 20.0 and d3_med >= 25.0 and d3_heavy <= 35.0,
		"d2_med=%.1f d3=[%.1f, %.1f, %.1f]" % [d2_med, d3_light, d3_med, d3_heavy]
	)
	_check(
		"2A Without base shield, Depth 2-3 bare player dies in 3..5 medium hits; Armor+BoonShield doubles survival",
		d2_htk_bare >= 3 and d2_htk_bare <= 5 and d3_htk_bare >= 3 and d3_htk_bare <= 5
		and d3_htk_def >= d3_htk_bare * 2,
		"d2_bare=%d d3_bare=%d d3_def=%d" % [d2_htk_bare, d3_htk_bare, d3_htk_def]
	)
	_check(
		"2A Depth 0 room clear speeds up noticeably after 2 boons (>= 25% faster) & Depth 3 avoids bullet-sponge bloat",
		d0_room0_bare_s >= 3.5 and d0_room0_boon_s <= d0_room0_bare_s * 0.78
		and d3_bare_lv5_ttk <= 0.85 and d3_build_lv5_ttk <= 0.35,
		"d0_r0_bare=%.2fs boon=%.2fs d3_lv5=%.2fs/%.2fs" % [d0_room0_bare_s, d0_room0_boon_s, d3_bare_lv5_ttk, d3_build_lv5_ttk]
	)

	stats_bare.queue_free()
	stats_2boon.queue_free()
	stats_late_build.queue_free()
	await get_tree().process_frame


func _test_4a_hades_boon_pool() -> void:
	print("=== 4A: HADES BOON POOL (4-SLOT FULL LOCK, 3-GOD CAP, 1.75x AFFINITY) ===")
	var player := _make_player()
	var mgr := player.boons

	# 1. Starter pick remains unrestricted across all 4 sins
	var seen_starter_sins := {}
	for s in 80:
		var rng := RandomNumberGenerator.new()
		rng.seed = 4000 + s
		var opening := BoonOffers.pick(mgr, rng, 3, -1, [], true)
		if not opening.is_empty():
			seen_starter_sins[opening[0].sin] = true
	_check("4A Starter pick remains unrestricted across all 4 core sins", seen_starter_sins.size() == 4, "sins=%s" % str(seen_starter_sins.keys()))

	# 2. Direct weight check: owned sin open-slot core gets exact 1.75x weight vs unowned sin
	mgr.clear()
	mgr.equip(SLOTH_GUN)
	var w_owned := BoonOffers._weight(SLOTH_BLADE, mgr, 1)
	var w_unowned := BoonOffers._weight(WRATH_BLADE, mgr, 1)
	_check(
		"4A Weight function gives owned sin exact 1.75x (7/4) over unowned sin",
		w_owned * 4 == w_unowned * 7 and w_owned > w_unowned,
		"owned=%d unowned=%d ratio=%.3f" % [w_owned, w_unowned, float(w_owned) / maxf(float(w_unowned), 1.0)]
	)

	# 3. Statistical affinity verification over 400 draws with 1 owned sin (SLOTH_GUN)
	var rng_aff := RandomNumberGenerator.new()
	rng_aff.seed = 20261210
	var owned_open_core_hits := 0
	var unowned_open_core_hits := 0
	for _i in 400:
		var offer := BoonOffers.pick(mgr, rng_aff, 3, -1, [], false)
		for card in offer:
			if card.core and card.slot != BoonData.Slot.GUN:
				if card.sin == BoonData.Sin.SLOTH:
					owned_open_core_hits += 1
				else:
					unowned_open_core_hits += 1
	var unowned_per_sin := float(unowned_open_core_hits) / 3.0
	var empirical_ratio := float(owned_open_core_hits) / maxf(unowned_per_sin, 1.0)
	_check(
		"4A Monte Carlo (400 draws): owned-sin core frequency exceeds unowned-sin average by ~1.75x (>= 1.45x)",
		empirical_ratio >= 1.45,
		"sloth_hits=%d unowned_avg=%.1f ratio=%.2fx" % [owned_open_core_hits, unowned_per_sin, empirical_ratio]
	)

	# 4. God Pool Cap = 3 before 4 slots are full (3 sins equipped, Pulse slot still OPEN)
	mgr.clear()
	mgr.equip(SLOTH_GUN)
	mgr.equip(FEAR_BLADE)
	mgr.equip(WRATH_DASH)
	_check(
		"4A 3 distinct core sins trigger god pool lock while 4th core slot is still open",
		BoonOffers.is_god_pool_locked(mgr) and not BoonOffers.all_core_slots_filled(mgr)
		and BoonOffers.owned_core_sins(mgr).size() == 3
	)
	var fourth_sin_leaks := 0
	var fourth_sin_filter_mismatch := 0
	var fourth_sin_filter_full := 0
	var rng_cap := RandomNumberGenerator.new()
	rng_cap.seed = 777123
	for i in 100:
		var offer := BoonOffers.pick(mgr, rng_cap, 3, -1, [], false)
		for card in offer:
			if card.sin == BoonData.Sin.SORROW or (card.rarity == BoonData.Rarity.DUAL and card.required_sins.has(BoonData.Sin.SORROW)):
				fourth_sin_leaks += 1
		var filtered_offer := BoonOffers.pick(mgr, rng_cap, 3, BoonData.Sin.SORROW, [], false)
		if filtered_offer.size() == 3:
			fourth_sin_filter_full += 1
		for card in filtered_offer:
			# 球色锁定心魔：带 SORROW 筛选的球只出悲伤系，即使神池已锁定。
			if not (card.sin == BoonData.Sin.SORROW or (card.rarity == BoonData.Rarity.DUAL and card.required_sins.has(BoonData.Sin.SORROW))):
				fourth_sin_filter_mismatch += 1
	_check(
		"4A 3-god pool locked: unfiltered draws stay in owned sins; SORROW-colored offers stay strictly SORROW",
		fourth_sin_leaks == 0 and fourth_sin_filter_mismatch == 0 and fourth_sin_filter_full == 100,
		"unfiltered_leaks=%d filtered_mismatch=%d filtered_full=%d" % [fourth_sin_leaks, fourth_sin_filter_mismatch, fourth_sin_filter_full]
	)

	# 5. 4 Core Slots Filled -> 100 random draws produce ZERO core swaps & ZERO unowned-sin cards
	mgr.equip(SLOTH_PULSE) # Now 4/4 slots filled with sins {SLOTH, FEAR, WRATH}
	_check("4A All 4 core slots detected as filled", BoonOffers.all_core_slots_filled(mgr))
	var full_swap_leaks := 0
	var full_unowned_leaks := 0
	var full_underfilled := 0
	var full_colored_mismatch := 0
	var full_colored_underfilled := 0
	var rng_full := RandomNumberGenerator.new()
	rng_full.seed = 999888
	var owned_set := {BoonData.Sin.SLOTH: true, BoonData.Sin.FEAR: true, BoonData.Sin.WRATH: true}
	for i in 100:
		var offer := BoonOffers.pick(mgr, rng_full, 3, -1, [], false)
		if offer.size() != 3:
			full_underfilled += 1
		for card in offer:
			if BoonOffers._would_replace(card, mgr):
				full_swap_leaks += 1
			if card.rarity == BoonData.Rarity.DUAL:
				for req in card.required_sins:
					if not owned_set.has(int(req)):
						full_unowned_leaks += 1
			elif not owned_set.has(card.sin):
				full_unowned_leaks += 1
		var colored_offer := BoonOffers.pick(mgr, rng_full, 3, BoonData.Sin.SORROW, [], false)
		if colored_offer.size() != 3:
			full_colored_underfilled += 1
		for card in colored_offer:
			if not (card.sin == BoonData.Sin.SORROW or (card.rarity == BoonData.Rarity.DUAL and card.required_sins.has(BoonData.Sin.SORROW))):
				full_colored_mismatch += 1
	_check(
		"4A 4 slots full -> 100 unfiltered draws yield 3 cards each, 0 core swaps, 0 unowned-sin cards",
		full_swap_leaks == 0 and full_unowned_leaks == 0 and full_underfilled == 0,
		"swaps=%d unowned=%d underfilled=%d" % [full_swap_leaks, full_unowned_leaks, full_underfilled]
	)
	_check(
		"4A 4 slots full -> SORROW-colored offer still yields 3 SORROW cards (orb color dictates realm)",
		full_colored_mismatch == 0 and full_colored_underfilled == 0,
		"mismatch=%d underfilled=%d" % [full_colored_mismatch, full_colored_underfilled]
	)

	# 6. Exhaust ALL owned-sin traits/duals -> Resonance Empowerment fallback fills 3 cards, 0 swaps, works in BoonPicker
	mgr.clear()
	mgr.equip(SLOTH_GUN)
	mgr.equip(SLOTH_BLADE)
	mgr.equip(SLOTH_DASH)
	mgr.equip(SLOTH_PULSE)
	for _pass in 3:
		for card in BoonCatalog.all():
			if card.sin == BoonData.Sin.SLOTH and not card.core and mgr.can_equip(card):
				mgr.equip(card)
	var rng_ex := RandomNumberGenerator.new()
	rng_ex.seed = 555666
	var fallback_offer := BoonOffers.pick(mgr, rng_ex, 3, -1, [], false)
	var all_res_owned := fallback_offer.size() == 3
	for card in fallback_offer:
		if not BoonOffers.is_resonance_offer(card) or card.sin != BoonData.Sin.SLOTH or BoonOffers._would_replace(card, mgr):
			all_res_owned = false
	_check(
		"4A Exhausted owned-sin traits fall back to 3 owned-sin Resonance Empowerment offers (0 swaps)",
		all_res_owned,
		"count=%d" % fallback_offer.size()
	)

	# Pick one resonance-fallback card through real BoonPicker and confirm Lv1 -> Lv2 upgrade
	var picker := PICKER_SCENE.instantiate() as BoonPicker
	add_child(picker)
	picker.setup(fallback_offer, mgr, "满槽测试", 1)
	await get_tree().process_frame
	var target_card := fallback_offer[0]
	var lv_before := mgr.get_boon_level(target_card.id)
	picker._choose(target_card)
	var confirm_opened := is_instance_valid(picker) and picker._confirmation.visible
	await get_tree().process_frame
	var lv_after := mgr.get_boon_level(target_card.id)
	_check(
		"4A Choosing a Resonance fallback card in BoonPicker upgrades owned boon Lv.1 -> Lv.2 without replacement dialog",
		lv_before == 1 and lv_after == 2 and not confirm_opened,
		"id=%s lv=%d->%d" % [target_card.id, lv_before, lv_after]
	)
	if is_instance_valid(picker):
		picker.queue_free()

	player.queue_free()
	await get_tree().process_frame
