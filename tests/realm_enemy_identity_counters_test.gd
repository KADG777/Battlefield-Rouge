extends Node3D
## Comprehensive headless runtime verification for the four-realm enemy identity
## reworks (Sorrow 4-unit, Sloth sharpening, Fear sharpening) and all 4 boon
## counter loops (Sloth->Wrath, Wrath->Sloth, Fear->Sorrow, Sorrow->Fear).
## Zero mocks: uses real SorrowRealm, Player, BoonManager, Enemy subclasses,
## Health/Hitbox, projectiles, and real physics frames.

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const SORROW_ENEMY_SCENE := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn")
const SLOTH_ENEMY_SCENE := preload("res://actors/enemy/sloth/sloth_enemy.tscn")
const FEAR_REAPER_SCENE := preload("res://actors/enemy/fear/fear_reaper.tscn")
const FEAR_REALM_ENEMY_SCENE := preload("res://actors/enemy/fear/fear_realm_enemy.tscn")
const WRATH_ENEMY_SCENE := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn")

var checks := 0
var failed := 0
var _floor_body: StaticBody3D


func _ready() -> void:
	await _run()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(250)
	await get_tree().process_frame
	print("REALM ENEMY IDENTITY & COUNTERS: %d checks, %d failed" % [checks, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _run() -> void:
	await _suite_sorrow_rework()
	await _suite_sloth_sharpening()
	await _suite_fear_sharpening()
	await _suite_counter_sloth_vs_wrath()
	await _suite_counter_wrath_vs_sloth()
	await _suite_counter_fear_vs_sorrow()
	await _suite_counter_sorrow_vs_fear()


func _make_flat_floor() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "TestArenaFloor"
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	var shape_node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120.0, 1.0, 120.0)
	shape_node.shape = box
	shape_node.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(shape_node)
	add_child(body)
	return body


func _make_player(pos: Vector3) -> Player:
	var p := PLAYER_SCENE.instantiate() as Player
	p.position = pos
	add_child(p)
	p.set_process_input(false)
	p.stats.set_modifier(&"test_no_shield", {
		Stats.MAX_SHIELD: {"mul": 0.0},
		Stats.MAX_HEALTH: {"add": 9900.0},
	})
	p.health.max_shield = 0.0
	p.health.shield_points = 0.0
	p.health.hurt_grace_seconds = 0.0
	p.health.health = p.health.max_health
	return p


func _clear_stage(nodes: Array) -> void:
	for n in nodes:
		if is_instance_valid(n):
			(n as Node).queue_free()
	await _frames(3)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _find_boon_by_id(id: String) -> BoonData:
	for card: BoonData in BoonCatalog.all():
		if card.id == id:
			return card
	return null


# ==============================================================================
# SUITE 1: Sorrow 4-unit real damage suite
# ==============================================================================
func _suite_sorrow_rework() -> void:
	var realm := SorrowRealm.new()
	add_child(realm)
	var player := _make_player(Vector3(0.0, 0.0, 8.0))
	realm.set_player(player)
	await _frames(5)

	# 1A. Sunken: enters channel -> releases tidal burst -> real HP damage to Player
	var sunken := SORROW_ENEMY_SCENE.instantiate() as SorrowRealmEnemy
	sunken.variant = 1
	sunken.position = Vector3(0.0, 0.0, 4.5)
	sunken.arena = realm
	add_child(sunken)
	sunken.setup(player, [])
	sunken.tidal_cooldown = 0.0

	var entered_sunken_channel := false
	for i in 30:
		await get_tree().physics_frame
		if sunken.is_casting_channel():
			entered_sunken_channel = true
			break
	_check("Sunken enters tidal channel (is_casting_channel == true)", entered_sunken_channel)

	var hp_before_tidal := player.health.health
	var tidal_cap := {"seen": false}
	var tidal_cb := func(ctx: Dictionary) -> void:
		if ctx.get("tag", &"") == &"sorrow_tidal_burst":
			tidal_cap["seen"] = true
	player.health.before_damage.connect(tidal_cb)
	for i in 110:
		await get_tree().physics_frame
		if sunken.tidal_bursts >= 1:
			break
	player.health.before_damage.disconnect(tidal_cb)
	var tidal_lost := hp_before_tidal - player.health.health
	_check("Sunken releases tidal burst (tidal_bursts >= 1)", sunken.tidal_bursts >= 1)
	_check("Sunken tidal burst deals real HP damage to Player (%.1f)" % tidal_lost,
		bool(tidal_cap["seen"]) and tidal_lost >= 19.5)
	sunken.queue_free()
	await _frames(3)
	player.position = Vector3(0.0, 0.0, 8.0)
	player.velocity = Vector3.ZERO

	# 1B. Mourner: enters channel, release_cry() spawns SorrowCry + 3 SorrowWaterShear
	var mourner := SORROW_ENEMY_SCENE.instantiate() as SorrowRealmEnemy
	mourner.variant = 3
	mourner.position = Vector3(0.0, 0.0, 2.0)
	mourner.arena = realm
	add_child(mourner)
	mourner.setup(player, [])
	var entered_mourner_channel := false
	for i in 90:
		await get_tree().physics_frame
		if mourner.is_casting_channel():
			entered_mourner_channel = true
			break
	_check("Mourner enters channel (is_casting_channel == true)", entered_mourner_channel)

	mourner.set_physics_process(false)
	var mourner_cap := {"cry": 0.0, "shear": 0.0}
	var mourner_cb := func(ctx: Dictionary) -> void:
		var tag: StringName = ctx.get("tag", &"")
		if tag == &"sorrow_cry":
			mourner_cap["cry"] = float(mourner_cap["cry"]) + float(ctx.get("damage", 0.0))
		elif ctx.get("source") == mourner:
			mourner_cap["shear"] = float(mourner_cap["shear"]) + float(ctx.get("damage", 0.0))
	player.health.before_damage.connect(mourner_cb)
	var hp_before_mourner := player.health.health
	mourner.release_cry()
	var spawned_cries := 0
	var spawned_shears := 0
	for child in get_children():
		if child is SorrowCry:
			spawned_cries += 1
		elif child is SorrowWaterShear:
			spawned_shears += 1
	_check("Mourner release_cry() spawns SorrowCry and 3 SorrowWaterShear blades",
		spawned_cries >= 1 and spawned_shears == 3 and mourner.shear_count == 3)
	await _frames(45)
	player.health.before_damage.disconnect(mourner_cb)
	var mourner_total_lost := hp_before_mourner - player.health.health
	var cry_dmg := float(mourner_cap["cry"])
	var shear_dmg := float(mourner_cap["shear"])
	_check("Mourner SorrowCry deals real HP damage (%.1f) + monochrome debuff" % cry_dmg,
		cry_dmg >= 11.5 and is_equal_approx(player.realm_effects.monochrome, 1.0))
	_check("Mourner SorrowWaterShear deals real HP damage (%.1f) + slows player (move=%.2f)" % [
		shear_dmg, player.realm_effects.move_multiplier],
		shear_dmg >= 13.5 and mourner_total_lost >= 25.0
		and player.realm_effects.effects.has(mourner._shear_effect_key)
		and player.realm_effects.move_multiplier < 0.75)
	mourner.queue_free()
	await _frames(4)

	# 1C. Corroder: base spit >= 22, resurface behind player backstab >= 26
	player.position = Vector3(0.0, 0.0, 8.0)
	player.rotation = Vector3.ZERO
	player.velocity = Vector3.ZERO
	var corroder := SORROW_ENEMY_SCENE.instantiate() as SorrowRealmEnemy
	corroder.variant = 0
	corroder.position = Vector3(0.0, 0.0, 3.5)
	corroder.arena = realm
	add_child(corroder)
	corroder.setup(player, [])
	corroder.set_physics_process(false)
	await _frames(2)
	var hp_base := player.health.health
	corroder.spit()
	await _frames(32)
	var base_spit_lost := hp_base - player.health.health
	_check("Corroder frontal spit deals >= 22 base damage (%.1f)" % base_spit_lost,
		base_spit_lost >= 21.9)

	corroder.set_physics_process(true)
	corroder.start_dive()
	for i in 90:
		await get_tree().physics_frame
		if corroder.dives >= 1:
			break
	corroder.set_physics_process(false)
	var resurfaced_behind := corroder.dives >= 1 and corroder.global_position.z > player.global_position.z
	_check("Corroder resurfaces behind player", resurfaced_behind)
	await _frames(2)
	var hp_backstab := player.health.health
	corroder.spit()
	await _frames(32)
	var backstab_lost := hp_backstab - player.health.health
	_check("Corroder behind-player spit deals >= 26 assassin burst damage (%.1f)" % backstab_lost,
		backstab_lost >= 25.9)
	corroder.queue_free()
	await _frames(3)

	# 1D. SorrowRealm Whirlpool: core tick + collapse pulse, dash_invulnerable & deprived avoid damage
	realm.clear_whirlpools()
	var spot := realm.spawn_whirlpool(Vector3(0.0, 0.0, 2.0))
	_check("SorrowRealm spawns active whirlpool on open water", spot != Vector3.INF and realm.active_whirlpool_count() >= 1)
	player.position = Vector3(spot.x, 0.0, spot.z)
	player.velocity = Vector3.ZERO
	var wp_cap := {"core_hits": 0, "core_dmg": 0.0, "pulse_hits": 0, "pulse_dmg": 0.0}
	var wp_cb := func(ctx: Dictionary) -> void:
		var tag: StringName = ctx.get("tag", &"")
		if tag == &"sorrow_whirlpool_core":
			wp_cap["core_hits"] = int(wp_cap["core_hits"]) + 1
			wp_cap["core_dmg"] = float(ctx.get("damage", 0.0))
		elif tag == &"sorrow_whirlpool_pulse":
			wp_cap["pulse_hits"] = int(wp_cap["pulse_hits"]) + 1
			wp_cap["pulse_dmg"] = float(ctx.get("damage", 0.0))
	player.health.before_damage.connect(wp_cb)
	var hp_before_wp := player.health.health
	for i in 220:
		player.position = Vector3(spot.x, 0.0, spot.z)
		player.velocity = Vector3.ZERO
		await get_tree().physics_frame
		if int(wp_cap["core_hits"]) >= 1 and int(wp_cap["pulse_hits"]) >= 1:
			break
	player.health.before_damage.disconnect(wp_cb)
	var wp_core_hits := int(wp_cap["core_hits"])
	var wp_core_dmg := float(wp_cap["core_dmg"])
	var wp_pulse_hits := int(wp_cap["pulse_hits"])
	var wp_pulse_dmg := float(wp_cap["pulse_dmg"])
	_check("Whirlpool core deals WHIRLPOOL_CORE_DAMAGE (hits=%d, dmg=%.1f)" % [wp_core_hits, wp_core_dmg],
		wp_core_hits >= 1 and is_equal_approx(wp_core_dmg, SorrowRealm.WHIRLPOOL_CORE_DAMAGE)
		and player.health.health < hp_before_wp)
	_check("Whirlpool collapse deals WHIRLPOOL_PULSE_DAMAGE (hits=%d, dmg=%.1f, pulses=%d)" % [
		wp_pulse_hits, wp_pulse_dmg, realm.whirlpool_pulse_count],
		wp_pulse_hits >= 1 and is_equal_approx(wp_pulse_dmg, SorrowRealm.WHIRLPOOL_PULSE_DAMAGE)
		and realm.whirlpool_pulse_count >= 1)

	player.dash.set_physics_process(false)
	player.health.dash_invulnerable = true
	var hp_dash := player.health.health
	var ticks_dash := realm.whirlpool_damage_ticks
	for i in 65:
		player.position = Vector3(spot.x, 0.0, spot.z)
		await get_tree().physics_frame
	_check("dash_invulnerable avoids whirlpool damage",
		is_equal_approx(player.health.health, hp_dash) and realm.whirlpool_damage_ticks == ticks_dash)
	player.health.dash_invulnerable = false
	player.dash.set_physics_process(true)

	realm.set_deprivation(true)
	var hp_dep := player.health.health
	var ticks_dep := realm.whirlpool_damage_ticks
	for i in 65:
		player.position = Vector3(spot.x, 0.0, spot.z)
		await get_tree().physics_frame
	_check("deprived SorrowRealm avoids whirlpool damage",
		is_equal_approx(player.health.health, hp_dep) and realm.whirlpool_damage_ticks == ticks_dep)
	realm.set_deprivation(false)

	await _clear_stage([player, realm])


# ==============================================================================
# SUITE 2: Sloth sharpening suite
# ==============================================================================
func _suite_sloth_sharpening() -> void:
	var floor_body := _make_flat_floor()
	var player := _make_player(Vector3(0.0, 0.0, 2.0))
	player.set_physics_process(false)
	await _frames(3)

	var anchor := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	anchor.kind = SlothEnemy.Kind.ANCHOR
	anchor.opening_delay = 0.0
	anchor.position = Vector3(0.0, 0.0, 0.0)
	add_child(anchor)

	var ally := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	ally.kind = SlothEnemy.Kind.LINGERER
	ally.opening_delay = 5.0
	ally.position = Vector3(5.0, 0.0, 0.0) # 5.0m <= 8.5m ANCHOR_BASTION_RADIUS
	add_child(ally)

	var unbuffed := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	unbuffed.kind = SlothEnemy.Kind.LINGERER
	unbuffed.opening_delay = 5.0
	unbuffed.position = Vector3(16.0, 0.0, 0.0) # > 8.5m
	add_child(unbuffed)

	anchor.setup(player, [])
	ally.setup(player, [])
	unbuffed.setup(player, [])
	ally.health.max_health = 300.0
	ally.health.health = 300.0
	unbuffed.health.max_health = 300.0
	unbuffed.health.health = 300.0
	await _frames(6)

	_check("Anchor grants nearby Sloth ally within 8.5m 30% bastion armor",
		is_equal_approx(ally.bastion_armor_reduction, 0.30)
		and is_equal_approx(unbuffed.bastion_armor_reduction, 0.0))

	var hp_unbuffed_before := unbuffed.health.health
	var hp_ally_before := ally.health.health
	unbuffed.health.apply_damage(40.0, Hitbox.BodyPart.BODY, player, {"tag": &"sloth_bastion_test"})
	ally.health.apply_damage(40.0, Hitbox.BodyPart.BODY, player, {"tag": &"sloth_bastion_test"})
	var unbuffed_lost := hp_unbuffed_before - unbuffed.health.health
	var ally_lost := hp_ally_before - ally.health.health
	_check("Bastion-armored ally takes exact 0.70x damage vs unbuffed baseline (%.1f vs %.1f)" % [
		ally_lost, unbuffed_lost],
		unbuffed_lost > 0.0 and is_equal_approx(ally_lost, unbuffed_lost * 0.70))

	# Anchor active field periodic gravity pulse real HP damage
	if not is_instance_valid(anchor.active_attack):
		anchor.cast_attack()
	var atk: SlothAttack = anchor.active_attack
	_check("Anchor launches SlothAttack field", is_instance_valid(atk))
	var hp_before_pulse := player.health.health
	var pulse_cap := {"seen": false}
	var pulse_cb := func(ctx: Dictionary) -> void:
		if ctx.get("tag", &"") == &"sloth_gravity_pulse":
			pulse_cap["seen"] = true
	player.health.before_damage.connect(pulse_cb)
	var observed_pulse_count := 0
	for i in 120:
		if is_instance_valid(atk):
			player.position = Vector3(atk.field_center.x, 0.0, atk.field_center.z)
			observed_pulse_count = maxi(observed_pulse_count, atk.pulse_count)
		await get_tree().physics_frame
		if observed_pulse_count >= 1 and bool(pulse_cap["seen"]):
			break
	player.health.before_damage.disconnect(pulse_cb)
	var pulse_lost := hp_before_pulse - player.health.health
	_check("Anchor active field emits gravity pulse (pulse_count >= 1) and deals real HP damage (%.1f)" % pulse_lost,
		observed_pulse_count >= 1 and bool(pulse_cap["seen"]) and pulse_lost >= 10.5)

	# Cooldown compression checks across Lingerer / Recluse / Anchor
	var lingerer_cd := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	lingerer_cd.kind = SlothEnemy.Kind.LINGERER
	lingerer_cd.position = Vector3(-6.0, 0.0, 0.0)
	add_child(lingerer_cd)
	lingerer_cd.setup(player, [])
	lingerer_cd.cast_attack()
	var cd_lingerer := lingerer_cd.cooldown_left

	var recluse_cd := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	recluse_cd.kind = SlothEnemy.Kind.RECLUSE
	recluse_cd.position = Vector3(-9.0, 0.0, 0.0)
	add_child(recluse_cd)
	recluse_cd.setup(player, [])
	recluse_cd.cast_attack()
	var cd_recluse := recluse_cd.cooldown_left

	var anchor_cd := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	anchor_cd.kind = SlothEnemy.Kind.ANCHOR
	anchor_cd.position = Vector3(-12.0, 0.0, 0.0)
	add_child(anchor_cd)
	anchor_cd.setup(player, [])
	anchor_cd.cast_attack()
	var cd_anchor := anchor_cd.cooldown_left

	_check("SlothEnemy cooldowns compressed (Lingerer=%.2f<=2.5, Recluse=%.2f<=2.5, Anchor=%.2f<=3.3)" % [
		cd_lingerer, cd_recluse, cd_anchor],
		cd_lingerer > 0.0 and cd_lingerer <= 2.5
		and cd_recluse > 0.0 and cd_recluse <= 2.5
		and cd_anchor > 0.0 and cd_anchor <= 3.3)

	await _clear_stage([anchor, ally, unbuffed, lingerer_cd, recluse_cd, anchor_cd, player, floor_body])


# ==============================================================================
# SUITE 3: Fear sharpening suite
# ==============================================================================
func _suite_fear_sharpening() -> void:
	var floor_body := _make_flat_floor()
	var player := _make_player(Vector3(0.0, 0.0, 6.0))
	player.set_physics_process(false)
	await _frames(3)

	var reaper := FEAR_REAPER_SCENE.instantiate() as FearReaper
	reaper.position = Vector3(0.0, 0.0, 0.0)
	add_child(reaper)
	reaper.setup(player, [])
	await _frames(5)

	_check("FearReaper.MAX_WISPS == 3, SUMMON_COOLDOWN == 3.8, FearWisp.SPEED == 8.0",
		FearReaper.MAX_WISPS == 3 and is_equal_approx(FearReaper.SUMMON_COOLDOWN, 3.8) and is_equal_approx(FearWisp.SPEED, 8.0))

	reaper._summon()
	var wisps := reaper.living_wisps()
	_check("FearReaper summons 3 active FearWisps (count=%d)" % wisps.size(), wisps.size() == 3)
	_check("Spawned FearWisp run_speed == 8.0", wisps.size() > 0 and is_equal_approx(wisps[0].run_speed, 8.0))

	# Move player into scythe range and trigger _scythe_strike() to rally wisps
	player.position = Vector3(0.0, 0.0, 2.5)
	reaper.set_physics_process(false)
	reaper._scythe_strike()
	var rallied_all := wisps.size() == 3
	for w: FearWisp in wisps:
		if not (w.rally_left > 0.0 and w._rally_speed_mult >= 1.25 and w._rally_trigger_range >= 3.4):
			rallied_all = false
	_check("FearReaper scythe strike rallies active FearWisps (boosted speed & trigger range)", rallied_all)

	# Verify rallied FearWisp lunge deals 10.0 real HP damage (8.0 base + 2.0 rally synergy)
	for i in range(1, wisps.size()):
		wisps[i].dismiss()
	var solo_wisp: FearWisp = wisps[0]
	player.position = Vector3(0.0, 0.0, 12.0)
	solo_wisp.global_position = Vector3(0.0, 1.0, 10.5)
	solo_wisp.attack_elapsed = -1.0
	var hp_before_lunge := player.health.health
	var wisp_cap := {"hits": 0}
	var wisp_cb := func(ctx: Dictionary) -> void:
		if ctx.get("source") == solo_wisp:
			wisp_cap["hits"] = int(wisp_cap["hits"]) + 1
	player.health.before_damage.connect(wisp_cb)
	for i in 80:
		await get_tree().physics_frame
		if int(wisp_cap["hits"]) >= 1 or not is_instance_valid(solo_wisp):
			break
	player.health.before_damage.disconnect(wisp_cb)
	var lunge_lost := hp_before_lunge - player.health.health
	_check("FearWisp lunge deals 10.0 damage (hits=%d, lost=%.1f)" % [int(wisp_cap["hits"]), lunge_lost],
		int(wisp_cap["hits"]) == 1 and is_equal_approx(lunge_lost, 10.0))

	await _clear_stage([reaper, player, floor_body])


# ==============================================================================
# SUITE 4A: Counter 1 (Sloth -> Wrath)
# ==============================================================================
func _suite_counter_sloth_vs_wrath() -> void:
	var floor_body := _make_flat_floor()
	var player := _make_player(Vector3(0.0, 0.0, 12.0))
	player.set_physics_process(false)
	await _frames(3)

	# Path A: set_external_slow on rushing Piercer
	var piercer := WRATH_ENEMY_SCENE.instantiate() as WrathRealmEnemy
	piercer.variant = WrathRealmEnemy.Variant.PIERCER
	piercer.position = Vector3(0.0, 0.0, 0.0)
	add_child(piercer)
	piercer.setup(player, [])
	piercer.health.max_health = 300.0
	piercer.health.health = 300.0
	piercer.attack_phase = WrathRealmEnemy.Attack.RUSH
	piercer.attack_left = 1.2
	piercer.locked_direction = Vector3(0.0, 0.0, 1.0)
	await _frames(2)
	var rush_speed := Vector2(piercer.velocity.x, piercer.velocity.z).length()
	_check("Piercer is actively charging in Attack.RUSH (speed=%.1f)" % rush_speed,
		piercer.is_charging_attack() and rush_speed > 5.0)

	piercer.set_external_slow(&"sloth_slow_test", 0.50)
	var braked_speed := Vector2(piercer.velocity.x, piercer.velocity.z).length()
	_check("Sloth slow hard-brakes Piercer to Attack.RECOVER with ~0 speed, sloth_brakes>=1, damp==0.50",
		piercer.attack_phase == WrathRealmEnemy.Attack.RECOVER
		and braked_speed < 0.05
		and piercer.sloth_brakes >= 1
		and is_equal_approx(piercer.charge_damage_damp_scale, 0.50))

	var vuln_cap := {"applied": false}
	var vuln_cb := func(ctx: Dictionary) -> void:
		if bool(ctx.get("counter_vulnerable_applied", false)):
			vuln_cap["applied"] = true
	piercer.health.before_damage.connect(vuln_cb)
	var hp_before_vuln := piercer.health.health
	piercer.health.apply_damage(20.0, Hitbox.BodyPart.BODY, player, {"tag": &"sloth_counter_followup"})
	piercer.health.before_damage.disconnect(vuln_cb)
	var vuln_lost := hp_before_vuln - piercer.health.health
	_check("Braked Piercer takes +30%% vulnerable bonus damage (%.1f, flag=%s)" % [vuln_lost, bool(vuln_cap["applied"])],
		bool(vuln_cap["applied"]) and is_equal_approx(vuln_lost, 26.0))

	# Path B: Real SlothEffect.apply_latency via BoonManager also triggers hard-brake
	var sloth_card := _find_boon_by_id(SlothEffect.GUN)
	var sloth_effect_braked := false
	if sloth_card != null:
		player.boons.equip(sloth_card)
		var sloth_fx := player.boons.effect_for(SlothEffect) as SlothEffect
		var piercer2 := WRATH_ENEMY_SCENE.instantiate() as WrathRealmEnemy
		piercer2.variant = WrathRealmEnemy.Variant.PIERCER
		piercer2.position = Vector3(5.0, 0.0, 0.0)
		add_child(piercer2)
		piercer2.setup(player, [])
		player.boons.register_enemy(piercer2)
		piercer2.attack_phase = WrathRealmEnemy.Attack.RUSH
		piercer2.attack_left = 1.2
		piercer2.locked_direction = Vector3(0.0, 0.0, 1.0)
		await _frames(2)
		sloth_fx.apply_latency(piercer2, SlothEffect.GUN)
		sloth_effect_braked = piercer2.attack_phase == WrathRealmEnemy.Attack.RECOVER and piercer2.sloth_brakes >= 1
		piercer2.queue_free()
	_check("Real SlothEffect.apply_latency hard-brakes rushing Piercer", sloth_effect_braked)

	await _clear_stage([piercer, player, floor_body])


# ==============================================================================
# SUITE 4B: Counter 2 (Wrath -> Sloth)
# ==============================================================================
func _suite_counter_wrath_vs_sloth() -> void:
	var floor_body := _make_flat_floor()
	var player := _make_player(Vector3(0.0, 0.0, 10.0))
	player.set_physics_process(false)
	await _frames(3)

	var anchor := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	anchor.kind = SlothEnemy.Kind.ANCHOR
	anchor.opening_delay = 5.0
	anchor.position = Vector3(0.0, 0.0, 0.0)
	add_child(anchor)

	var target_sloth := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	target_sloth.kind = SlothEnemy.Kind.LINGERER
	target_sloth.opening_delay = 5.0
	target_sloth.position = Vector3(4.0, 0.0, 0.0)
	add_child(target_sloth)

	anchor.setup(player, [])
	target_sloth.setup(player, [])
	target_sloth.health.max_health = 300.0
	target_sloth.health.health = 300.0
	await _frames(6)
	_check("Sloth target starts with 30% bastion armor from nearby Anchor",
		is_equal_approx(target_sloth.bastion_armor_reduction, 0.30))

	# Equip real Wrath boon and trigger WrathBoons.knock
	var wrath_card := _find_boon_by_id(WrathBoons.GUN)
	_check("Found Wrath boon card for WrathBoons.knock", wrath_card != null)
	player.boons.equip(wrath_card)
	player.boons.register_enemy(target_sloth)
	var wrath_fx := player.boons.effect_for(WrathBoons) as WrathBoons

	var hp_before_knock := target_sloth.health.health
	var break_cap := {"seen": false}
	var break_cb := func(ctx: Dictionary) -> void:
		if ctx.get("tag", &"") == &"wrath_bastion_break" and bool(ctx.get("true_damage", false)):
			break_cap["seen"] = true
	target_sloth.health.before_damage.connect(break_cb)
	wrath_fx.knock(target_sloth, Vector3.RIGHT, 5.0, {"tag": &"wrath_knock_test"})
	target_sloth.health.before_damage.disconnect(break_cb)
	var immediate_break_lost := hp_before_knock - target_sloth.health.health

	_check("Wrath knock immediately strips bastion armor (reduction == 0.0)",
		is_equal_approx(target_sloth.bastion_armor_reduction, 0.0) and target_sloth.bastion_stripped_left > 0.0)
	_check("Wrath bastion break deals immediate true damage (%.1f)" % immediate_break_lost,
		bool(break_cap["seen"]) and is_equal_approx(immediate_break_lost, 18.0))

	var followup_cap := {"applied": false}
	var followup_cb := func(ctx: Dictionary) -> void:
		if bool(ctx.get("bastion_break_applied", false)):
			followup_cap["applied"] = true
	target_sloth.health.before_damage.connect(followup_cb)
	var hp_before_followup := target_sloth.health.health
	target_sloth.health.apply_damage(40.0, Hitbox.BodyPart.BODY, player, {"tag": &"wrath_followup_test"})
	target_sloth.health.before_damage.disconnect(followup_cb)
	var followup_lost := hp_before_followup - target_sloth.health.health
	_check("Stripped Sloth target takes +25%% bastion break bonus damage (%.1f, flag=%s)" % [
		followup_lost, bool(followup_cap["applied"])],
		bool(followup_cap["applied"]) and is_equal_approx(followup_lost, 50.0))

	# Also verify heavy apply_impact (>= 6.0) strips bastion armor on a second Sloth target
	var target_sloth2 := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	target_sloth2.kind = SlothEnemy.Kind.LINGERER
	target_sloth2.opening_delay = 5.0
	target_sloth2.position = Vector3(-4.0, 0.0, 0.0)
	add_child(target_sloth2)
	target_sloth2.setup(player, [])
	await _frames(5)
	var had_armor2 := target_sloth2.bastion_armor_reduction > 0.25
	target_sloth2.apply_impact(Vector3.LEFT, 7.0, 0.25)
	_check("Heavy apply_impact (>= 6.0) also strips Sloth bastion armor",
		had_armor2 and is_equal_approx(target_sloth2.bastion_armor_reduction, 0.0))

	await _clear_stage([anchor, target_sloth, target_sloth2, player, floor_body])


# ==============================================================================
# SUITE 4C: Counter 3 (Fear -> Sorrow)
# ==============================================================================
func _suite_counter_fear_vs_sorrow() -> void:
	var realm := SorrowRealm.new()
	add_child(realm)
	var player := _make_player(Vector3(0.0, 0.0, 8.0))
	player.set_physics_process(false)
	realm.set_player(player)
	await _frames(4)

	# 3A. Critical hit interrupts channeling Mourner and deals +35% bonus
	var mourner := SORROW_ENEMY_SCENE.instantiate() as SorrowRealmEnemy
	mourner.variant = 3
	mourner.position = Vector3(0.0, 0.0, 2.0)
	mourner.arena = realm
	add_child(mourner)
	mourner.setup(player, [])
	mourner.health.max_health = 400.0
	mourner.health.health = 400.0
	for i in 90:
		await get_tree().physics_frame
		if mourner.is_casting_channel():
			break
	_check("Mourner is actively channeling before Fear counter", mourner.is_casting_channel())

	var cap_m := {"trigger": &""}
	var cb_m := func(ctx: Dictionary) -> void:
		cap_m["trigger"] = ctx.get("counter_trigger", &"")
	mourner.health.before_damage.connect(cb_m)
	var hp_m_before := mourner.health.health
	mourner.health.apply_damage(40.0, Hitbox.BodyPart.BODY, player, {
		"critical": true,
		"tag": &"fear_crit_counter_test",
	})
	mourner.health.before_damage.disconnect(cb_m)
	var m_lost := hp_m_before - mourner.health.health
	var trigger_seen: StringName = cap_m["trigger"]
	_check("Crit against channeling Mourner interrupts cast, staggers, and deals +35%% (%.1f, trigger=%s)" % [
		m_lost, str(trigger_seen)],
		not mourner.is_casting_channel()
		and mourner.counter_interrupt_count >= 1
		and mourner._impact_left > 0.0
		and trigger_seen == &"fear_counters_sorrow"
		and is_equal_approx(m_lost, 40.0 * 1.35))

	# 3B. Headshot weakpoint interrupts channeling Sunken and deals +35% bonus
	var sunken := SORROW_ENEMY_SCENE.instantiate() as SorrowRealmEnemy
	sunken.variant = 1
	sunken.position = Vector3(3.0, 0.0, 5.0)
	sunken.arena = realm
	add_child(sunken)
	sunken.setup(player, [])
	sunken.health.max_health = 400.0
	sunken.health.health = 400.0
	sunken.tidal_cooldown = 0.0
	for i in 30:
		await get_tree().physics_frame
		if sunken.is_casting_channel():
			break
	_check("Sunken is actively channeling before headshot counter", sunken.is_casting_channel())

	var cap_s := {"trigger": &""}
	var cb_s := func(ctx: Dictionary) -> void:
		cap_s["trigger"] = ctx.get("counter_trigger", &"")
	sunken.health.before_damage.connect(cb_s)
	var hp_s_before := sunken.health.health
	var hs_mult := sunken.health.headshot_multiplier
	sunken.health.apply_damage(40.0, Hitbox.BodyPart.HEAD, player, {
		"tag": &"fear_headshot_counter_test",
	})
	sunken.health.before_damage.disconnect(cb_s)
	var s_lost := hp_s_before - sunken.health.health
	var sunken_trigger: StringName = cap_s["trigger"]
	_check("Headshot weakpoint interrupts channeling Sunken with +35%% bonus (%.1f, trigger=%s)" % [
		s_lost, str(sunken_trigger)],
		not sunken.is_casting_channel()
		and sunken.counter_interrupt_count >= 1
		and sunken._impact_left > 0.0
		and sunken_trigger == &"fear_counters_sorrow"
		and is_equal_approx(s_lost, 40.0 * hs_mult * 1.35))

	await _clear_stage([mourner, sunken, player, realm])


# ==============================================================================
# SUITE 4D: Counter 4 (Sorrow -> Fear)
# ==============================================================================
func _suite_counter_sorrow_vs_fear() -> void:
	var floor_body := _make_flat_floor()
	var player := _make_player(Vector3(0.0, 0.0, 12.0))
	player.set_physics_process(false)
	await _frames(3)

	# Fear swarm cluster: primary Trembler at origin, secondary FearWisp at 3.6m (> 3.0 base radius!),
	# secondary Trembler at 3.8m (> 3.0 base radius, inside expanded 4.35m radius!)
	var primary_fear := FEAR_REALM_ENEMY_SCENE.instantiate() as FearRealmEnemy
	primary_fear.variant = FearRealmEnemy.Variant.TREMBLER
	primary_fear.position = Vector3(0.0, 0.0, 0.0)
	add_child(primary_fear)
	primary_fear.setup(player, [])
	primary_fear.set_physics_process(false)

	var reaper_owner := FEAR_REAPER_SCENE.instantiate() as FearReaper
	reaper_owner.position = Vector3(0.0, 0.0, -14.0)
	add_child(reaper_owner)
	reaper_owner.setup(player, [])
	reaper_owner.set_physics_process(false)

	var wisp := preload("res://actors/enemy/fear/fear_wisp.tscn").instantiate() as FearWisp
	add_child(wisp)
	wisp.activate(Vector3(3.6, 0.4, 0.0), reaper_owner, player)
	wisp.set_physics_process(false)
	wisp.health.max_health = 100.0
	wisp.health.health = 80.0

	var trembler := FEAR_REALM_ENEMY_SCENE.instantiate() as FearRealmEnemy
	trembler.variant = FearRealmEnemy.Variant.TREMBLER
	trembler.position = Vector3(0.0, 0.0, 3.8)
	add_child(trembler)
	trembler.setup(player, [])
	trembler.set_physics_process(false)
	trembler.health.max_health = 200.0
	trembler.health.health = 200.0

	# Control non-Fear cluster far away (base radius = 3.0):
	# wrath_near at 2.0m (inside base), wrath_far at 3.6m (outside base)
	var wrath_src := WRATH_ENEMY_SCENE.instantiate() as WrathRealmEnemy
	wrath_src.variant = WrathRealmEnemy.Variant.PIERCER
	wrath_src.position = Vector3(30.0, 0.0, 0.0)
	add_child(wrath_src)
	wrath_src.setup(player, [])
	wrath_src.set_physics_process(false)

	var wrath_near := WRATH_ENEMY_SCENE.instantiate() as WrathRealmEnemy
	wrath_near.variant = WrathRealmEnemy.Variant.PIERCER
	wrath_near.position = Vector3(32.0, 0.0, 0.0)
	add_child(wrath_near)
	wrath_near.setup(player, [])
	wrath_near.set_physics_process(false)
	wrath_near.health.max_health = 200.0
	wrath_near.health.health = 200.0

	var wrath_far := WRATH_ENEMY_SCENE.instantiate() as WrathRealmEnemy
	wrath_far.variant = WrathRealmEnemy.Variant.PIERCER
	wrath_far.position = Vector3(33.6, 0.0, 0.0)
	add_child(wrath_far)
	wrath_far.setup(player, [])
	wrath_far.set_physics_process(false)
	wrath_far.health.max_health = 200.0
	wrath_far.health.health = 200.0

	for e in [primary_fear, wisp, trembler, wrath_src, wrath_near, wrath_far]:
		player.boons.register_enemy(e)
	await _frames(3)

	# Control burst on non-Fear enemy
	var hp_wrath_near0 := wrath_near.health.health
	var hp_wrath_far0 := wrath_far.health.health
	var control_hits := SorrowSplash.burst(
		player.boons,
		{"target": wrath_src, "dealt": 50.0, "proc_depth": 0},
		3.0, 0.5, &"sorrow_ctrl_test", 0.0, 0
	)
	var wrath_near_lost := hp_wrath_near0 - wrath_near.health.health
	var wrath_far_lost := hp_wrath_far0 - wrath_far.health.health
	_check("Non-Fear SorrowSplash hits within base radius (%.1f) and misses beyond 3.0m (%.1f)" % [
		wrath_near_lost, wrath_far_lost],
		control_hits.has(wrath_near) and not control_hits.has(wrath_far)
		and is_equal_approx(wrath_near_lost, 25.0) and is_equal_approx(wrath_far_lost, 0.0))

	# Fear swarm burst with same base radius=3.0 -> expands to 4.35m, 1.60x damage, suppresses Trembler blink
	var hp_wisp0 := wisp.health.health
	var hp_trembler0 := trembler.health.health
	var fear_hits := SorrowSplash.burst(
		player.boons,
		{"target": primary_fear, "dealt": 50.0, "proc_depth": 0},
		3.0, 0.5, &"sorrow_fear_test", 0.0, 0
	)
	var wisp_lost := hp_wisp0 - wisp.health.health
	var trembler_lost := hp_trembler0 - trembler.health.health
	_check("SorrowSplash expands radius on Fear swarm to hit secondary targets beyond base 3.0m",
		fear_hits.has(wisp) and fear_hits.has(trembler))
	_check("SorrowSplash deals 1.60x amplified damage to fragile Fear swarm (wisp=%.1f, trembler=%.1f)" % [
		wisp_lost, trembler_lost],
		is_equal_approx(wisp_lost, 40.0) and is_equal_approx(trembler_lost, 40.0))

	var has_counter_log := false
	for entry in trembler.counter_trigger_log:
		if entry.get("counter", &"") == &"sorrow_counters_fear":
			has_counter_log = true
			break
	_check("Sorrow chain counter suppresses Trembler stealth/blink (suppressed=%.2f, try_blink=%s)" % [
		trembler.stealth_suppressed_left, str(trembler.try_blink())],
		trembler.stealth_suppressed_left > 0.0 and not trembler.try_blink() and has_counter_log)

	await _clear_stage([primary_fear, reaper_owner, wisp, trembler, wrath_src, wrath_near, wrath_far, player, floor_body])
