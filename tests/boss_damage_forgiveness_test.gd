extends Node3D
## Verification for the four-layer player forgiveness & boss damage calibration:
## 1) Post-hit hurt grace (i-frames) blocks same-frame / 0.1s overlapping bursts
## 2) Healthy-HP One-Shot Protection (OSP) prevents single-hit instakills >= 55% HP
## 3) Player (team == 0) is immune to enemy 1.5x headshot crits; enemy headshots & DPS intact
## 4) All 4 realm bosses across Depth 0..3 cannot one-shot an 83 HP player
## 5) True damage, Rift cost, environmental penalty/fatal, and low-HP lethal hits work intact

const PLAYER_SCENE := preload("res://actors/player/player.tscn")

var _checks := 0
var _failed := 0


func _ready() -> void:
	await _run()
	for child in get_children():
		child.queue_free()
	await _frames(3)
	OS.delay_msec(120)
	await get_tree().process_frame
	print("BOSS_DAMAGE_FORGIVENESS: %s (%d checks, %d failed)" % [
		"PASS" if _failed == 0 else "FAIL", _checks, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _run() -> void:
	await _test_four_bosses_83hp_across_depths()
	await _test_live_depth3_boss_attacks_survive_83hp()
	await _test_hurt_grace_lifecycle_and_dot()
	await _test_osp_healthy_vs_low_hp_and_monotonicity()
	await _test_headshot_and_enemy_dps_preservation()
	await _test_true_damage_rift_and_environmental_bypass()


func _make_player(hp_value: float = 83.0) -> Player:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.health.set_physics_process(false)
	player.health.max_health = 100.0
	player.health.health = hp_value
	player.health.shield_points = 0.0
	player.health.max_shield = 0.0
	player.health.clear_hurt_grace()
	return player


func _make_dummy_source(source_team: int = 1) -> Node:
	var n := Health.new()
	n.team = source_team
	add_child(n)
	return n


func _test_four_bosses_83hp_across_depths() -> void:
	var scales: Array = RunDirector.BOSS_DAMAGE_SCALES
	_check("BOSS_DAMAGE_SCALES has 4 strictly increasing depth entries (%.2f..%.2f)" % [
		float(scales[0]), float(scales[3])],
		scales.size() == 4
		and float(scales[0]) < float(scales[1])
		and float(scales[1]) < float(scales[2])
		and float(scales[2]) < float(scales[3])
		and float(scales[3]) <= 1.25)

	var enemy_src := _make_dummy_source(1)
	for d in 4:
		var scale := float(scales[d])

		# --- WrathSpire: 7-pellet P2 fan + 5 eruptions + 3 fissure waves same-frame ---
		var p_wrath := _make_player(83.0)
		for _i in 7:
			p_wrath.health.apply_damage(WrathSpire.DASH_FAN_DAMAGE * scale, Hitbox.BodyPart.HEAD, enemy_src, {"tag": &"projectile"})
		for _i in 5:
			p_wrath.health.apply_damage(18.0 * scale, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"spire_eruption"})
		for _i in 3:
			p_wrath.health.apply_damage(15.0 * scale, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"wrath_wave"})
		var wrath_lost := 83.0 - p_wrath.health.health
		_check("Depth %d WrathSpire overlapping fan+eruption+fissure cannot one-shot 83 HP player (lost=%.1f, hp=%.1f)" % [
			d, wrath_lost, p_wrath.health.health],
			not p_wrath.health.is_dead()
			and is_equal_approx(wrath_lost, WrathSpire.DASH_FAN_DAMAGE * scale)
			and p_wrath.health.health > 50.0)
		p_wrath.queue_free()

		# --- SlothColossus: Lethargy Collapse + Slam Wave + Gravity Well + 4 Cannon burst ---
		var p_sloth := _make_player(83.0)
		var collapse_dealt := p_sloth.health.apply_damage(
			SlothLethargyCollapse.COLLAPSE_DAMAGE * scale, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sloth_lethargy_collapse"})
		p_sloth.health.apply_damage(SlothColossusAttack.WAVE_DAMAGE * scale, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"colossus_slam"})
		p_sloth.health.apply_damage(SlothGravityWell.COLLAPSE_DAMAGE * scale, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sloth_gravity_collapse"})
		for _i in 4:
			p_sloth.health.apply_damage(SlothColossusAttack.CANNON_DAMAGE * scale, Hitbox.BodyPart.HEAD, enemy_src, {"tag": &"projectile"})
		_check("Depth %d SlothColossus heavy collapse + overlaps cannot one-shot 83 HP (single=%.1f, hp=%.1f)" % [
			d, collapse_dealt, p_sloth.health.health],
			not p_sloth.health.is_dead()
			and collapse_dealt <= 34.0
			and is_equal_approx(83.0 - p_sloth.health.health, collapse_dealt))
		p_sloth.queue_free()

		# --- FearOculus: Sniper Lock HEAD + 3 Mirror Salvos + Beam tick overlap ---
		var p_fear := _make_player(83.0)
		var sniper_dealt := p_fear.health.apply_damage(
			FearOculus.SNIPER_BEAM_DAMAGE * scale, Hitbox.BodyPart.HEAD, enemy_src, {"tag": &"oculus_sniper_lock"})
		for _i in 3:
			p_fear.health.apply_damage(FearOculusMirror.SALVO_DAMAGE * scale, Hitbox.BodyPart.HEAD, enemy_src, {"tag": &"projectile"})
		p_fear.health.apply_damage(FearOculus.BEAM_DAMAGE * scale, Hitbox.BodyPart.HEAD, enemy_src, {"tag": &"oculus_beam"})
		_check("Depth %d FearOculus sniper HEAD + mirror salvos + beam cannot one-shot 83 HP (single=%.1f, hp=%.1f)" % [
			d, sniper_dealt, p_fear.health.health],
			not p_fear.health.is_dead()
			and sniper_dealt <= 34.0
			and is_equal_approx(sniper_dealt, FearOculus.SNIPER_BEAM_DAMAGE * scale)
			and is_equal_approx(83.0 - p_fear.health.health, sniper_dealt))
		p_fear.queue_free()

		# --- SorrowMonolith: Breach + Wall + Slap + Water Shock + 25 Rain Tears (also unbuffered) ---
		var p_sorrow := _make_player(83.0)
		p_sorrow.health.unbuffered = true
		var breach_dealt := p_sorrow.health.apply_damage(
			SorrowMonolith.BREACH_DAMAGE * scale, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sorrow_breach"})
		p_sorrow.health.apply_damage(SorrowTsunamiWall.WALL_DAMAGE * scale, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sorrow_tsunami_wall"})
		p_sorrow.health.apply_damage(SorrowMonolith.SLAP_DAMAGE * scale, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"monolith_slap"})
		for _i in 25:
			p_sorrow.health.apply_damage(8.0 * scale, Hitbox.BodyPart.HEAD, enemy_src, {"tag": &"projectile"})
		_check("Depth %d SorrowMonolith breach + wall + 25 tears under unbuffered cannot one-shot 83 HP (single=%.1f, hp=%.1f)" % [
			d, breach_dealt, p_sorrow.health.health],
			not p_sorrow.health.is_dead()
			and breach_dealt <= 34.0
			and is_equal_approx(83.0 - p_sorrow.health.health, breach_dealt)
			and p_sorrow.health.hurt_invulnerable
			and is_equal_approx(p_sorrow.health.hurt_grace_remaining(), Health.DEFAULT_UNBUFFERED_HURT_GRACE_SECONDS))
		p_sorrow.queue_free()

	enemy_src.queue_free()
	await _frames(2)


func _test_live_depth3_boss_attacks_survive_83hp() -> void:
	var d3_scale := RunDirector.boss_damage_scale(3)
	var bench := preload("res://tests/fear_oculus_bench.tscn").instantiate()
	add_child(bench)
	var player: Player = bench.player
	var boss: FearOculus = bench.boss
	player.position = Vector3(0.0, 0.02, 8.0)
	player.set_physics_process(false)
	player.dash.set_physics_process(false)
	player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	player.health.max_health = 100.0
	player.health.health = 83.0
	player.health.shield_points = 0.0
	player.health.clear_hurt_grace()
	boss.set_physics_process(false)
	boss.realm_damage_scale = d3_scale
	await _frames(3)

	# Fire live FearOculus cutting beam raycast + ring projectiles at Depth 3 against 83 HP player.
	var direction := (player.global_position + Vector3.UP * 1.4 - boss.eye_position()).normalized()
	boss.start_attack(1)
	boss.beam_damage(direction)
	var hp_after_beam := player.health.health
	var beam_lost := 83.0 - hp_after_beam
	# Immediate follow-up beam tick on same frame must be blocked by hurt_grace.
	boss.beam_damage(direction)
	_check("live Depth 3 FearOculus beam ray deals <= 22.5 (no 1.5x headshot) and blocks immediate repeat (lost=%.1f, hp=%.1f)" % [
		beam_lost, player.health.health],
		not player.health.is_dead()
		and beam_lost > 0.0
		and beam_lost <= 22.5
		and is_equal_approx(player.health.health, hp_after_beam))

	bench.queue_free()
	await _frames(3)


func _test_hurt_grace_lifecycle_and_dot() -> void:
	var enemy_src := _make_dummy_source(1)
	var player := _make_player(100.0)
	var blocked_hits := [0]
	player.health.blocked.connect(func(_amt: float, _s: Node): blocked_hits[0] += 1)

	# First real hit (>= 5.0) deals full damage and grants 0.40s hurt grace.
	var first := player.health.apply_damage(18.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"projectile"})
	_check("first hit deals full damage and activates 0.40s hurt_grace",
		is_equal_approx(first, 18.0)
		and is_equal_approx(player.health.health, 82.0)
		and player.health.hurt_invulnerable
		and is_equal_approx(player.health.hurt_grace_remaining(), Health.DEFAULT_PLAYER_HURT_GRACE_SECONDS))

	# Follow-up hit at 0.10s is blocked.
	player.health._physics_process(0.10)
	var blocked_mid := player.health.apply_damage(25.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"projectile"})
	_check("follow-up hit at 0.10s inside hurt_grace is blocked",
		is_zero_approx(blocked_mid) and is_equal_approx(player.health.health, 82.0) and blocked_hits[0] == 1)

	# Clearing invulnerable / dash_invulnerable never wipes hurt_invulnerable.
	player.health.invulnerable = false
	player.health.dash_invulnerable = false
	player.health.revival_invulnerable = false
	_check("hurt_invulnerable stays independent from shield/dash/revival flags",
		player.health.hurt_invulnerable and player.health.hurt_grace_remaining() > 0.25)

	# ignore_hurt_grace context bypasses window when explicitly requested.
	var forced := player.health.apply_damage(10.0, Hitbox.BodyPart.BODY, enemy_src, {"ignore_hurt_grace": true})
	_check("ignore_hurt_grace context explicitly bypasses hurt_grace",
		is_equal_approx(forced, 10.0) and is_equal_approx(player.health.health, 72.0))

	# After total 0.42s, hurt_grace expires and normal hits resume.
	player.health._physics_process(0.32)
	_check("hurt_grace expires cleanly after 0.40s",
		not player.health.hurt_invulnerable and is_zero_approx(player.health.hurt_grace_remaining()))
	var after_grace := player.health.apply_damage(12.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"projectile"})
	_check("hit after hurt_grace expiration lands normally",
		is_equal_approx(after_grace, 12.0) and is_equal_approx(player.health.health, 60.0))

	# Unbuffered (Sorrow deprivation) keeps 0.25s anti-overlap grace window.
	player.health.clear_hurt_grace()
	player.health.unbuffered = true
	player.health.apply_damage(10.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sorrow_tide"})
	player.health._physics_process(0.10)
	var unbuf_blocked := player.health.apply_damage(10.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"projectile"})
	player.health._physics_process(0.16)
	var unbuf_resumed := player.health.apply_damage(10.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"projectile"})
	_check("unbuffered preserves 0.25s anti-overlap grace then resumes",
		is_zero_approx(unbuf_blocked) and is_equal_approx(unbuf_resumed, 10.0))

	# Small DOT / ground hazard ticks do NOT grant hurt_grace (cannot cheese boss attacks).
	player.health.clear_hurt_grace()
	player.health.unbuffered = false
	player.health.health = 100.0
	var resin1 := player.health.apply_damage(5.5, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sloth_resin", "kind": &"proc", "proc_depth": 1})
	var resin2 := player.health.apply_damage(5.5, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sloth_resin", "kind": &"proc", "proc_depth": 1})
	var whirlpool := player.health.apply_damage(6.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sorrow_whirlpool_core"})
	var lava := player.health.apply_damage(12.0, Hitbox.BodyPart.BODY, null, {"tag": &"lava"})
	var tiny := player.health.apply_damage(3.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"direct"})
	_check("sloth_resin/whirlpool_core/lava hazards and <5.0 micro-hits never grant free hurt_grace",
		is_equal_approx(resin1, 5.5) and is_equal_approx(resin2, 5.5)
		and is_equal_approx(whirlpool, 6.0) and is_equal_approx(lava, 12.0)
		and is_equal_approx(tiny, 3.0)
		and not player.health.hurt_invulnerable)

	player.queue_free()
	enemy_src.queue_free()
	await _frames(2)


func _test_osp_healthy_vs_low_hp_and_monotonicity() -> void:
	var enemy_src := _make_dummy_source(1)

	# Healthy (83/100 >= 55%) taking extreme 150 damage -> OSP saves at 12 HP, preserves lethal_guard, grants hurt_grace.
	var p := _make_player(83.0)
	var guard_calls := [0]
	p.health.lethal_guard = func(_ctx: Dictionary) -> float:
		guard_calls[0] += 1
		return 50.0
	var osp_dealt := p.health.apply_damage(150.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sorrow_breach"})
	_check("OSP saves 83/100 HP player from 150-dmg one-shot at 12 HP without spending lethal_guard",
		not p.health.is_dead()
		and is_equal_approx(p.health.health, 12.0)
		and is_equal_approx(osp_dealt, 71.0)
		and bool(p.health.last_damage_context.get("osp_triggered", false))
		and guard_calls[0] == 0
		and p.health.hurt_invulnerable)

	# After hurt_grace expires, player at 12 HP (< 55%) taking 25 dmg triggers lethal_guard (no immortal lock).
	p.health._physics_process(0.45)
	p.health.apply_damage(25.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sorrow_breach"})
	_check("low-HP follow-up after OSP + hurt_grace triggers lethal_guard normally",
		guard_calls[0] == 1 and is_equal_approx(p.health.health, 50.0))

	# Low HP (30/100 < 55%) without lethal_guard dies cleanly.
	p.health.lethal_guard = Callable()
	p.health.clear_hurt_grace()
	p.health.health = 30.0
	p.health.apply_damage(45.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sorrow_breach"})
	_check("low HP (30/100) lethal hit kills cleanly without OSP",
		p.health.is_dead() and not bool(p.health.last_damage_context.get("osp_triggered", false)))
	p.queue_free()

	# Exact 55.0/100.0 boundary (IEEE-754 100.0 * 0.55 = 55.00000000000001) must trigger OSP;
	# strictly below threshold (54.9/100.0) must NOT trigger OSP.
	var p_exact := _make_player(55.0)
	var exact_dealt := p_exact.health.apply_damage(100.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sorrow_breach"})
	_check("exact 55.0/100.0 HP triggers OSP and survives at 12 HP despite IEEE-754 rounding",
		not p_exact.health.is_dead()
		and is_equal_approx(p_exact.health.health, 12.0)
		and is_equal_approx(exact_dealt, 43.0)
		and bool(p_exact.health.last_damage_context.get("osp_triggered", false)))
	p_exact.queue_free()

	var p_below := _make_player(54.9)
	p_below.health.apply_damage(100.0, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"sorrow_breach"})
	_check("54.9/100.0 HP below OSP threshold dies cleanly without OSP",
		p_below.health.is_dead() and not bool(p_below.health.last_damage_context.get("osp_triggered", false)))
	p_below.queue_free()

	# Monotonicity check: at 83/100 HP, higher incoming damage never leaves strictly more HP.
	var prev_hp := 100.0
	var monotonic := true
	for dmg in [30.0, 50.0, 70.0, 75.0, 90.0, 200.0]:
		var probe := _make_player(83.0)
		probe.health.apply_damage(dmg, Hitbox.BodyPart.BODY, enemy_src, {"tag": &"direct"})
		if probe.health.health > prev_hp + 0.001:
			monotonic = false
		prev_hp = probe.health.health
		probe.queue_free()
	_check("OSP damage curve is strictly monotonic (larger hit never leaves more HP)",
		monotonic and is_equal_approx(prev_hp, 12.0))

	enemy_src.queue_free()
	await _frames(2)


func _test_headshot_and_enemy_dps_preservation() -> void:
	var enemy_src := _make_dummy_source(1)
	var player := _make_player(100.0)

	# Player HEAD hit = 1.0x (no 1.5x enemy headshot crit), body_part preserved.
	var head_dealt := player.health.apply_damage(20.0, Hitbox.BodyPart.HEAD, enemy_src, {"ignore_hurt_grace": true})
	var limb_dealt := player.health.apply_damage(20.0, Hitbox.BodyPart.LIMB, enemy_src, {"ignore_hurt_grace": true})
	_check("player team==0 ignores 1.5x HEAD crit (1.0x) while preserving LIMB 0.6x and body_part",
		is_equal_approx(head_dealt, 20.0)
		and is_equal_approx(limb_dealt, 12.0))

	# Enemy team==1 keeps 1.5x headshot, weakpoint_multiplier, AND full same-frame rapid/shotgun DPS.
	var enemy_hp := Health.new()
	enemy_hp.team = 1
	enemy_hp.max_health = 500.0
	add_child(enemy_hp)
	var e_head := enemy_hp.apply_damage(20.0, Hitbox.BodyPart.HEAD, player)
	var e_wp := enemy_hp.apply_damage(20.0, Hitbox.BodyPart.HEAD, player, {"weakpoint_multiplier": 1.8})
	var shotgun_total := 0.0
	for _pellet in 8:
		shotgun_total += enemy_hp.apply_damage(15.0, Hitbox.BodyPart.BODY, player)
	# Also verify enemy has NO OSP (single 500-dmg hit kills a full-HP enemy).
	var enemy_oneshot := Health.new()
	enemy_oneshot.team = 1
	enemy_oneshot.max_health = 100.0
	add_child(enemy_oneshot)
	enemy_oneshot.apply_damage(120.0, Hitbox.BodyPart.BODY, player)
	_check("enemy team==1 keeps 1.5x headshot, weakpoint_multiplier, 8-pellet shotgun DPS, and no OSP",
		is_equal_approx(e_head, 30.0)
		and is_equal_approx(e_wp, 36.0)
		and is_equal_approx(shotgun_total, 120.0)
		and not enemy_hp.hurt_invulnerable
		and enemy_oneshot.is_dead())

	enemy_hp.queue_free()
	enemy_oneshot.queue_free()
	player.queue_free()
	enemy_src.queue_free()
	await _frames(2)


func _test_true_damage_rift_and_environmental_bypass() -> void:
	var enemy_src := _make_dummy_source(1)

	# Rift cost works even while hurt_invulnerable is active.
	var p1 := _make_player(80.0)
	p1.health.grant_hurt_grace(0.40)
	var rift_dealt := p1.health.apply_rift_cost(20.0, 1.0)
	_check("apply_rift_cost bypasses hurt_grace and deducts exact 20 HP",
		is_equal_approx(rift_dealt, 20.0) and is_equal_approx(p1.health.health, 60.0))

	# Environmental penalty (abyss fall 30 HP) bypasses hurt_grace & OSP.
	var fall_dealt := p1.health.apply_damage(30.0, Hitbox.BodyPart.BODY, null, {"environmental_penalty": true, "tag": &"abyss"})
	_check("environmental_penalty bypasses hurt_grace and deducts 30 HP",
		is_equal_approx(fall_dealt, 30.0) and is_equal_approx(p1.health.health, 30.0))
	p1.queue_free()

	# True damage bypasses both hurt_grace and OSP, killing from full HP.
	var p2 := _make_player(100.0)
	p2.health.grant_hurt_grace(0.40)
	p2.health.apply_damage(150.0, Hitbox.BodyPart.BODY, enemy_src, {"true_damage": true})
	_check("apply_damage with true_damage bypasses hurt_grace and OSP",
		p2.health.is_dead())
	p2.queue_free()

	# Environmental fatal kills from full HP even during hurt_grace.
	var p3 := _make_player(100.0)
	p3.health.grant_hurt_grace(0.40)
	p3.health.apply_damage(999.0, Hitbox.BodyPart.BODY, null, {"environmental_fatal": true})
	_check("environmental_fatal bypasses hurt_grace and OSP",
		p3.health.is_dead())
	p3.queue_free()

	enemy_src.queue_free()
	await _frames(2)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if not condition:
		_failed += 1
		push_error("[FAIL] " + label)
		print("[FAIL] " + label)
	else:
		print("[PASS] " + label)
