extends Node3D
## Cross-family integration: real production Player/Enemy/Hitbox/Projectile,
## explicit simulation stepping, and no manufactured combat-event dispatches.

const ENEMY_SCENE := preload("res://actors/enemy/enemy.tscn")
const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const GUNS := ["sloth_gun_pulse", "fear_gaze_pierce", "wrath_gun_cannon", "sorrow_gun_needles"]
const BLADES := ["sloth_blade_cleave", "fear_flash_backstab", "wrath_blade_sweep", "sorrow_blade_tide"]

var _failed := 0
var _finished := false
var _player: Player
var _manager: BoonManager
var _cards: Dictionary = {}
var _actors: Array[Node] = []
var _walls: Array[Node] = []
var _events: Array[Dictionary] = []


func _ready() -> void:
	await _run()
	var ok := _failed == 0 and _finished
	print("%s (%d failed, finished=%s)" % ["ALL PASSED" if ok else "FAIL", _failed, _finished])
	if is_instance_valid(_manager):
		_manager.clear()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(100)
	await get_tree().process_frame
	get_tree().quit(0 if ok else 1)


func _run() -> void:
	var catalog := BoonCatalog.all()
	_check("complete catalog contains 52 family cards, six dual cards, and twelve pride edicts", catalog.size() == 70)
	for card in catalog:
		_check("stable card ID is unique: " + card.id, not _cards.has(card.id))
		_cards[card.id] = card
	if catalog.size() != 70:
		return
	_test_no_orphan_events()
	_floor()
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	_player.set_physics_process(false)
	_player.weapon.set_process(false)
	_player.melee.set_process(false)
	_player.dash.set_physics_process(false)
	_player.weapon.data = _player.weapon.data.duplicate() as WeaponData
	_player.weapon.data.damage = 10.0
	_player.weapon.data.hip_spread = 0.0
	_player.weapon.data.ads_spread = 0.0
	_player.stats.base[Stats.MAX_HEALTH] = 5000.0
	_player.stats.changed.emit()
	_manager = _player.boons
	_manager.set_physics_process(false)
	_manager.event_dispatched.connect(_record)
	await _frames(3, false)
	await _test_eligibility()
	await _test_privileged_without_dual()
	await _test_slumber_magma()
	await _test_tearful_panic()
	await _test_spiteful_deluge()
	await _test_frozen_paranoia()
	await _test_suffocating_mire()
	await _test_hysterical_rampage()
	_finished = true


func _test_no_orphan_events() -> void:
	var dual_src := FileAccess.get_file_as_string("res://buffs/dual/dual_boon_manager.gd")
	var on_event_pos := dual_src.find("func on_event(")
	var next_func_pos := dual_src.find("\nfunc ", on_event_pos + 1)
	var on_event_body := dual_src.substr(on_event_pos, next_func_pos - on_event_pos)
	var listener_rx := RegEx.new()
	listener_rx.compile('&"([a-z0-9_]+)"')
	var listened: Array[String] = []
	for m in listener_rx.search_all(on_event_body):
		var ev := m.get_string(1)
		if not listened.has(ev):
			listened.append(ev)
	_check("DualBoonManager.on_event listens to expected combat events", listened.size() >= 6)

	var dispatched: Dictionary = {}
	var dispatch_rx := RegEx.new()
	dispatch_rx.compile('dispatch\\(&"([a-z0-9_]+)"')
	var sources: Array[String] = ["res://buffs/boon_manager.gd"]
	var dir := DirAccess.open("res://buffs/effects")
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while not fname.is_empty():
			if fname.ends_with(".gd"):
				sources.append("res://buffs/effects/" + fname)
			fname = dir.get_next()
		dir.list_dir_end()
	for path in sources:
		var text := FileAccess.get_file_as_string(path)
		for m in dispatch_rx.search_all(text):
			dispatched[m.get_string(1)] = path
	var orphans: Array[String] = []
	for ev in listened:
		if not dispatched.has(ev):
			orphans.append(ev)
	_check("every event listened by DualBoonManager has a live dispatcher in buffs/ (orphans=%s)" % str(orphans), orphans.is_empty())


func _test_eligibility() -> void:
	for id: String in DualBoonManager.PAIRS:
		await _reset()
		var pair: Array = DualBoonManager.PAIRS[id]
		var card: BoonData = _cards[id]
		_check(id + " is excluded without its cores", not _eligible(id))
		_equip(GUNS[pair[0]])
		_check(id + " is excluded with only its first core", not _eligible(id))
		var found_trait := false
		for candidate: BoonData in _cards.values():
			if candidate.sin == pair[1] and not candidate.core and candidate.rarity in [BoonData.Rarity.COMMON, BoonData.Rarity.RARE]:
				_manager.equip(candidate)
				found_trait = true
				break
		_check(id + " cannot substitute a trait for its missing core", found_trait and not _eligible(id))
		_manager.clear()
		_equip(GUNS[pair[0]])
		_equip(GUNS[pair[1]])
		_check(id + " cannot retain a replaced core in the same slot", not _eligible(id))
		_manager.clear()
		_equip(GUNS[pair[0]])
		_equip(BLADES[pair[1]])
		_check(id + " enters the real eligible pool with two different core slots", _eligible(id))
		var offer_rng := RandomNumberGenerator.new()
		offer_rng.seed = 2026 + pair[0] * 17 + pair[1] * 31
		var seen_in_offers := false
		for _roll in 40:
			var picked := BoonOffers.pick(_manager, offer_rng, 3)
			if picked.any(func(c: BoonData) -> bool: return c.id == id):
				seen_in_offers = true
				break
		_check(id + " appears reliably in BoonOffers once both prerequisite cores are equipped", seen_in_offers)
		_check(id + " equips through prerequisite validation", _manager.request_equip(card))
		var dual := _dual()
		_check(id + " becomes active after equip", dual != null and dual._active(id))
		if id == "dual_slumber_magma":
			_check("slumber magma no longer penalizes fire rate or melee speed", is_equal_approx(_player.stats.get_value(Stats.FIRE_RATE), 1.0) and is_equal_approx(_player.stats.get_value(Stats.MELEE_SPEED), 1.0))
		_equip(BLADES[pair[0]])
		_check(id + " immediately loses synergy after a prerequisite core is replaced", not dual._active(id))


func _test_privileged_without_dual() -> void:
	await _reset(["sloth_gun_pulse", "fear_flash_backstab"])
	var enemy := _enemy(Vector3(5, 0, 0))
	var sloth = _family("sloth")
	var fear = _family("fear")
	sloth.apply_latency(enemy)
	fear.apply_panic(enemy)
	var before := enemy.health.health
	var amount := _manager.apply_damage(enemy, 10.0, {"kind": &"proc", "proc_depth": 1, "tag": &"privilege_probe"})
	_check("two independent statuses give 10-to-14 damage even without a dual card", is_equal_approx(amount, 14.0) and is_equal_approx(before - enemy.health.health, 14.0) and _dual() == null)
	await _frames(2, false)
	before = enemy.health.health
	var blast := ReloadCharge.blast(self, enemy.global_position + Vector3.UP, _player, 10.0, 2.0)
	_actors.append(blast)
	_check("legacy physical blast receives the same dual-status bonus through Health", is_equal_approx(before - enemy.health.health, 14.0) and blast.get_meta("targets_hit") == 1)
	before = enemy.health.health
	enemy.health.apply_damage(10.0, Hitbox.BodyPart.BODY)
	_check("environmental damage cannot inherit the player's status bonus", is_equal_approx(before - enemy.health.health, 10.0))
	fear.status_for(enemy).clear()
	amount = _manager.apply_damage(enemy, 10.0, {"kind": &"proc", "proc_depth": 1, "tag": &"privilege_probe"})
	_check("one remaining status removes the global forty-percent bonus", is_equal_approx(amount, 10.0))


func _test_slumber_magma() -> void:
	# 1. Shooting a latent enemy injects bonus clock pressure via real hit_after.
	await _reset(["sloth_gun_pulse", "wrath_blade_sweep", "dual_slumber_magma"])
	var dummy := _enemy(Vector3(0, 0, -5))
	await _frames(2, false)
	var sloth = _family("sloth")
	var clock: LatencyStatus = sloth.apply_latency(dummy)
	var before_pressure := clock.burst_damage()
	var before_remaining := clock.remaining
	await _shoot_body(dummy)
	var after_pressure := clock.burst_damage()
	_check("slumber magma injects extra shot pressure and advances clock countdown on hit_after", after_pressure >= before_pressure + 25.0 and clock.remaining <= before_remaining - 0.30)

	# 2. Clock detonation launches latent enemies into a real wall, erupts lava spikes,
	#    and reapplies a fresh Sloth clock onto nearby bystanders hit by the magma.
	await _reset(["sloth_gun_pulse", "wrath_blade_sweep", "dual_slumber_magma"])
	_wall(Vector3(0, 1.5, -2.2), Vector3(12, 3, .3))
	var first := _enemy(Vector3(-2, 0, 0))
	var second := _enemy(Vector3(2, 0, 0))
	var bystander := _enemy(Vector3(-0.4, 0, -1.7))
	await _frames(3, false)
	sloth = _family("sloth")
	sloth.apply_latency(first)
	sloth.apply_latency(second)
	var initial_a := first.global_position
	var initial_b := second.global_position
	var bystander_before := bystander.health.health
	(sloth.clocks[first.get_instance_id()] as LatencyStatus).detonate()
	await _frames(36)
	var walls := _events_for(&"wall_slam").filter(func(entry: Dictionary) -> bool: return entry.context.get("wall_impact", false))
	var hit_ids: Dictionary = {}
	for event in walls:
		hit_ids[event.context.target.get_instance_id()] = true
	_check("sloth detonation physically launches both latent enemies into a real wall", hit_ids.has(first.get_instance_id()) and hit_ids.has(second.get_instance_id()) and first.global_position.distance_to(initial_a) > 1.0 and second.global_position.distance_to(initial_b) > 1.0)
	_check("real wall contacts cause damage, stun, and spawned magma spikes", first.health.health < 4900 and second.health.health < 4900 and first.boon_stunned and second.boon_stunned and not _dual()._pools.is_empty())
	_check("magma eruption damages nearby bystander and applies a fresh Sloth clock", bystander.health.health < bystander_before - 50.0 and sloth.has_latency(bystander))

	# 3. Open-area enemy-to-enemy collision also triggers magma spikes.
	await _reset(["sloth_gun_pulse", "wrath_blade_sweep", "dual_slumber_magma"])
	var launcher := _enemy(Vector3(0, 0, -4))
	var target_e := _enemy(Vector3(0, 0, -5.2))
	await _frames(2, false)
	sloth = _family("sloth")
	sloth.apply_latency(launcher)
	var target_hp := target_e.health.health
	(sloth.clocks[launcher.get_instance_id()] as LatencyStatus).detonate()
	await _frames(28)
	_check("slumber slam enemy-to-enemy impact also erupts magma spikes", target_e.health.health < target_hp - 60.0 and not _dual()._pools.is_empty())


func _test_tearful_panic() -> void:
	await _reset(["fear_gaze_pierce", "sorrow_blade_tide", "dual_tearful_panic"])
	var victim := _enemy(Vector3.ZERO)
	var nearby := _enemy(Vector3(3.2, 0, 0))
	var outside := _enemy(Vector3(8, 0, 0))
	var fear = _family("fear")
	var sorrow = _family("sorrow")
	fear.apply_panic(victim)
	var nearby_hp_before := nearby.health.health
	var start := nearby.global_position
	await _shoot_facet(victim)
	_check("a real pistol ray hitting a physical flaw creates the tearful pool", not _events_for(&"fear_flaw_broken").is_empty() and not _dual()._pools.is_empty())
	_check("tearful pool rests on the physical ground below the chest facet", not _dual()._pools.is_empty() and absf(_dual()._pools[0].node.global_position.y - 0.03) < 0.02)
	_check("tearful pool deals initial implosion damage and slows nearby enemies", nearby.health.health < nearby_hp_before - 20.0 and is_equal_approx(nearby.boon_movement_scale, 0.6))
	_check("tearful pool gives five actual erosion layers inside its radius only", sorrow.erosion_layers(victim) == 5 and sorrow.erosion_layers(nearby) == 5 and sorrow.erosion_layers(outside) == 0)
	await _frames(8, false)
	var mid_dist := nearby.global_position.distance_to(victim.global_position)
	_check("tearful pull moves the enemy through CharacterBody physics toward the break", mid_dist < start.distance_to(victim.global_position) - .2)
	# Step across a sustained pool pulse (0.5s) and confirm ongoing erosion + pull.
	sorrow._remove_state(nearby.get_instance_id())
	_check("probe cleared erosion before testing sustained pool pulse", sorrow.erosion_layers(nearby) == 0)
	await _frames(36)
	_check("active tearful pool reapplies erosion during its sustained duration", sorrow.erosion_layers(nearby) >= 1)

	# Sole Fear core = fear_flash_backstab (backstab crit without physical facets) still triggers Tearful Panic!
	await _reset(["sorrow_gun_needles", "fear_flash_backstab", "dual_tearful_panic"])
	sorrow = _family("sorrow")
	var back_victim := _enemy(Vector3(0, 0, -2.0))
	var back_nearby := _enemy(Vector3(2.2, 0, -2.0))
	back_victim.rotation = Vector3.ZERO # Faces -Z; player at -0.5 is behind (+Z).
	_player.global_position = Vector3(0, 0, -0.5)
	await _frames(2, false)
	_player.melee._strike_one(_player.melee.blade_data, _manager.hitbox_of(back_victim), _player.global_position + Vector3.UP, Vector3.FORWARD)
	_check("fear_flash_backstab sole core triggers tearful pool and 5 erosion via real backstab crit", not _dual()._pools.is_empty() and sorrow.erosion_layers(back_nearby) == 5)


func _test_spiteful_deluge() -> void:
	# 1. Wrath -> Sorrow: real wall slam erupts boiling deluge (damage + erosion + tear drop).
	await _reset(["wrath_gun_cannon", "sorrow_blade_tide", "dual_spiteful_deluge"])
	_wall(Vector3(0, 1.5, -2.5), Vector3(12, 3, .3))
	var slammed := _enemy(Vector3(0, 0, -0.8))
	var adjacent := _enemy(Vector3(2.2, 0, -1.8))
	await _frames(3, false)
	var wrath = _family("wrath")
	var sorrow = _family("sorrow")
	var tears_before: int = sorrow.tears.size()
	var adj_hp_before := adjacent.health.health
	wrath.knock(slammed, Vector3.FORWARD, 3.0, {"kind": &"gun", "proc_depth": 0})
	await _frames(30)
	_check("wall slam triggers deluge splash damage and >=3 erosion layers on nearby enemy", adjacent.health.health < adj_hp_before - 40.0 and sorrow.erosion_layers(adjacent) >= 3)
	_check("wall slam spawns a real Sorrow tear crystal to accelerate tear bursts", sorrow.tears.size() == tears_before + 1)

	# 2. Sorrow 3-tear full burst -> Wrath violent wall launch + magma blast.
	await _reset(["sorrow_gun_needles", "wrath_blade_sweep", "dual_spiteful_deluge"])
	_wall(Vector3(0, 1.5, -7.2), Vector3(14, 3, .3))
	var primary := _enemy(Vector3(0, 0, -5.0))
	var wing := _enemy(Vector3(2.0, 0, -5.2))
	await _frames(3, false)
	sorrow = _family("sorrow")
	for _i in 3:
		sorrow.spawn_tear(_player.global_position + Vector3(0, 0, -0.5))
	await _frames(20)
	_check("collecting three real tears charges full tear burst", sorrow._charge == SorrowEffect.CHARGE_MAX)
	var wing_before := wing.health.health
	var wing_pos_before := wing.global_position
	_events.clear()
	await _shoot_body(primary)
	await _frames(36)
	_check("real full tear burst dispatches sorrow_tear_burst", not _events_for(&"sorrow_tear_burst").is_empty())
	var deluge_slams := _events_for(&"wall_slam").filter(func(e: Dictionary) -> bool: return e.context.get("wall_impact", false) and e.context.get("dual_deluge_launch", false))
	_check("full tear burst erupts boiling magma and violently launches enemies into a real wall", not deluge_slams.is_empty() and wing.health.health < wing_before - 70.0 and wing.global_position.distance_to(wing_pos_before) > 0.8)

	# 3. Sorrow splash kill -> shocks nearby surviving enemy toward wall.
	await _reset(["sorrow_gun_needles", "wrath_blade_sweep", "dual_spiteful_deluge"])
	_wall(Vector3(0, 1.5, -7.2), Vector3(14, 3, .3))
	var anchor := _enemy(Vector3(0, 0, -5.0))
	var fragile := _enemy(Vector3(1.5, 0, -5.0))
	var neighbor := _enemy(Vector3(2.6, 0, -5.4))
	fragile.health.health = 1.0
	await _frames(3, false)
	var neighbor_pos_before := neighbor.global_position
	_events.clear()
	await _shoot_body(anchor)
	await _frames(36)
	_check("real Sorrow splash kill shockwave launches nearby survivor toward a wall", fragile.health.is_dead() and neighbor.global_position.distance_to(neighbor_pos_before) > 0.8)

	# 4. Sole Sorrow core = sorrow_dash_ribbon consumes 3-tear charge on real dash landing -> sorrow_tear_burst!
	await _reset(["wrath_gun_cannon", "sorrow_dash_ribbon", "dual_spiteful_deluge"])
	_wall(Vector3(0, 1.5, -8.5), Vector3(14, 3, .3))
	sorrow = _family("sorrow")
	for _i in 3:
		sorrow.spawn_tear(_player.global_position + Vector3(0, 0, -0.5))
	await _frames(20)
	_check("sorrow_dash_ribbon sole core collects three real tears to max charge", sorrow._charge == SorrowEffect.CHARGE_MAX)
	var dash_target := _enemy(Vector3(0, 0, -6.4))
	var dash_hp_before := dash_target.health.health
	_events.clear()
	_player.global_position = Vector3(0, 0.05, 0)
	_player.velocity = Vector3.DOWN
	_player.move_and_slide()
	_player.dash.try_dash()
	_player.dash._physics_process(0.2)
	await _frames(36)
	_check("real sorrow_dash_ribbon landing consumes full tear charge and triggers deluge wall launch", sorrow._charge == 0 and not _events_for(&"sorrow_tear_burst").is_empty() and dash_target.health.health < dash_hp_before - 50.0)


func _test_frozen_paranoia() -> void:
	await _reset(["fear_gaze_pierce", "sloth_blade_cleave", "dual_frozen_paranoia"])
	var enemy := _enemy(Vector3(0, 0, -8))
	var behind_wall := _enemy(Vector3(0, 0, -14))
	_wall(Vector3(0, 1.5, -11), Vector3(8, 3, .3))
	var fear = _family("fear")
	var sloth = _family("sloth")
	var status: PanicFlawStatus = fear.apply_panic(enemy)
	_player.weapon.camera.look_at(enemy.global_position + Vector3.UP)

	# 1. Stationary gaze applies strong 0.2x slow and scaled 3.8x flaw area; behind wall untouched.
	_manager._physics_process(.01)
	_check("standing still and aiming applies eighty-percent slow and scaled physical area", is_equal_approx(enemy.boon_movement_scale, .2) and is_equal_approx(status.area_multiplier, 3.8))
	_check("enemy behind a solid wall is unaffected by gaze", is_equal_approx(behind_wall.boon_movement_scale, 1.0))

	# 2. High-mobility FPS hip-fire run-and-gun (default Obsidian Pistol has no ADS!) STILL works!
	_player.velocity = Vector3(4, 0, 0)
	_manager._physics_process(.01)
	_check("moving with non-ADS default weapon retains run-and-gun gaze slow (0.3x) and huge flaw area", is_equal_approx(enemy.boon_movement_scale, .3) and is_equal_approx(status.area_multiplier, 3.8))

	# 3. Real weapon ADS while moving strengthens slow to 0.2x.
	var prev_data := _player.weapon.data
	var ads_data := _player.weapon.data.duplicate() as WeaponData
	ads_data.secondary_mode = WeaponData.SecondaryMode.ADS
	_player.weapon.data = ads_data
	_player.weapon.aiming = true
	_manager._physics_process(.01)
	_check("real weapon ADS while moving intensifies gaze slow to 0.2x", is_equal_approx(enemy.boon_movement_scale, .2) and is_equal_approx(status.area_multiplier, 3.8))
	_player.weapon.aiming = false
	_player.weapon.data = prev_data

	# 4. Turning away retains gaze briefly during linger window, then restores cleanly.
	_player.weapon.camera.look_at(Vector3(8, 1, 0))
	_manager._physics_process(.2)
	_check("brief aim flick retains gaze during the 0.6s linger window", enemy.boon_movement_scale < 0.5 and is_equal_approx(status.area_multiplier, 3.8))
	_manager._physics_process(.5)
	_check("after linger expires, turning away restores speed and flaw area", is_equal_approx(enemy.boon_movement_scale, 1.0) and is_equal_approx(status.area_multiplier, 1.0))

	# 5. Shooting a gazed enemy automatically applies Sloth latency through real hit_after.
	_player.weapon.camera.look_at(enemy.global_position + Vector3.UP)
	_manager._physics_process(.01)
	await _shoot_body(enemy)
	_check("hitting a gazed enemy applies real Sloth latency clock", sloth.has_latency(enemy))

	# 6. Sustained gaze (0.45s) automatically manifests a Fear flaw on a fresh enemy.
	var fresh := _enemy(Vector3(8, 0, 0))
	_player.weapon.camera.look_at(fresh.global_position + Vector3.UP)
	for _step in 30:
		_manager._physics_process(0.02)
	_check("sustained 0.45s gaze automatically manifests a real Fear flaw with enlarged area", fear.has_panic(fresh) and is_equal_approx(fear.status_for(fresh).area_multiplier, 3.8))


func _test_suffocating_mire() -> void:
	# 1. Gun + Blade cores ONLY (no dash/pulse cores!) -> sloth_burst spawns a real mire zone!
	await _reset(["sloth_gun_pulse", "sorrow_blade_tide", "dual_suffocating_mire"])
	var sloth = _family("sloth")
	var sorrow = _family("sorrow")
	var victim := _enemy(Vector3(6, 0, 0))
	var outsider := _enemy(Vector3(18, 0, 0))
	await _frames(2, false)
	sloth.apply_latency(victim)
	(sloth.clocks[victim.get_instance_id()] as LatencyStatus).detonate()
	var projectile := Projectile.spawn(self, Vector3(6, 1, .5), Vector3.FORWARD, victim, 5.0, 20.0, [])
	projectile.set_physics_process(false)
	_manager._physics_process(.01)
	_check("sloth burst spawns a real mire zone even with only gun and blade cores", not _dual()._regions().is_empty() and is_equal_approx(victim.boon_attack_scale, .5) and is_equal_approx(outsider.boon_attack_scale, 1.0))
	var bullet_start := projectile.global_position
	projectile._physics_process(.1)
	_check("hostile projectile slows to five percent speed inside auto-spawned mire", is_equal_approx(projectile.boon_time_scale, .05) and is_equal_approx(projectile.global_position.distance_to(bullet_start), .1))
	projectile.queue_free()

	# 2. Staying in mire periodically adds erosion and accelerates Sloth clock pressure.
	sloth.apply_latency(victim)
	var clock: LatencyStatus = sloth.clocks[victim.get_instance_id()]
	var pressure_before := clock.burst_damage()
	var erosion_before: int = sorrow.erosion_layers(victim)
	_manager._physics_process(0.8)
	_check("mire periodically applies Sorrow erosion and accelerates Sloth clock pressure", sorrow.erosion_layers(victim) > erosion_before and clock.burst_damage() > pressure_before)

	# 3. Double tears on ALL 3 real Sorrow tear paths: splash_kill, saturation, and latent death!
	# 3a. Splash kill inside mire -> 2 tears (fresh loadout with Sorrow gun + Sloth blade).
	await _reset(["sorrow_gun_needles", "sloth_blade_cleave", "dual_suffocating_mire"])
	sloth = _family("sloth")
	sorrow = _family("sorrow")
	var seed_enemy := _enemy(Vector3(6, 0, 0))
	await _frames(2, false)
	sloth.apply_latency(seed_enemy)
	(sloth.clocks[seed_enemy.get_instance_id()] as LatencyStatus).detonate()
	_manager._physics_process(.01)
	var anchor := _enemy(Vector3(6, 0, 1.0))
	var splash_victim := _enemy(Vector3(6.8, 0, 1.0))
	splash_victim.health.health = 1.0
	await _frames(2, false)
	sorrow._tear_drop_cooldown = 0.0
	var tears_before: int = sorrow.tears.size()
	await _shoot_body(anchor)
	_check("real Sorrow splash_kill inside mire emits two real tears", splash_victim.health.is_dead() and sorrow.tears.size() - tears_before == 2)

	# 3b. Erosion saturation inside mire -> 2 tears.
	var sat_victim := _enemy(Vector3(6.2, 0, -0.8))
	await _frames(2, false)
	tears_before = sorrow.tears.size()
	sorrow.add_erosion(sat_victim, 5)
	_check("real Sorrow erosion saturation inside mire emits two real tears", sorrow.tears.size() - tears_before == 2)

	# 3c. Enemy OUTSIDE mire but carrying Sloth latency dying with erosion -> 2 tears!
	var latent_outside := _enemy(Vector3(16, 0, 0))
	await _frames(2, false)
	sloth.apply_latency(latent_outside)
	sorrow.add_erosion(latent_outside, 2)
	sorrow._tear_drop_cooldown = 0.0
	tears_before = sorrow.tears.size()
	_manager.apply_damage(latent_outside, 10000.0, {"tag": &"mire_latent_death", "proc_depth": 1})
	_check("a latent enemy dying outside mire still emits two real tears", sorrow.tears.size() - tears_before == 2)

	# 3d. Reversed equip order (Sloth equipped BEFORE Sorrow) still doubles tear drop for latent enemy!
	await _reset(["sloth_blade_cleave", "sorrow_gun_needles", "dual_suffocating_mire"])
	sloth = _family("sloth")
	sorrow = _family("sorrow")
	var ordered_victim := _enemy(Vector3(16, 0, 0))
	await _frames(2, false)
	sloth.apply_latency(ordered_victim)
	sorrow.add_erosion(ordered_victim, 2)
	sorrow._tear_drop_cooldown = 0.0
	tears_before = sorrow.tears.size()
	_manager.apply_damage(ordered_victim, 10000.0, {"tag": &"mire_order_probe", "proc_depth": 1})
	_check("equipping Sloth before Sorrow still emits two real tears for a latent enemy death", sorrow.tears.size() - tears_before == 2)

	# 4. Sorrow Abyss pools are included in water_regions() and act as mire.
	await _reset(["sloth_gun_pulse", "sorrow_blade_tide", "sorrow_abyss", "dual_suffocating_mire"])
	sorrow = _family("sorrow")
	var pool_enemy := _enemy(Vector3(10, 0, 0))
	sorrow._open_pool(Vector3(10, 0, 0))
	_manager._physics_process(.01)
	_check("Sorrow Abyss pool merges into water_regions and suppresses enemies as mire", is_equal_approx(pool_enemy.boon_attack_scale, .5))


func _test_hysterical_rampage() -> void:
	await _reset(["fear_gaze_pierce", "wrath_blade_sweep", "dual_hysterical_rampage"])
	_wall(Vector3(0, 1.5, 2.2), Vector3(12, 3, .3))
	var victim := _enemy(Vector3.ZERO)
	var remote := _enemy(Vector3(12, 0, 0))
	var fear = _family("fear")
	fear.apply_panic(victim)
	fear.apply_panic(remote)
	var before := remote.health.health
	await _shoot_facet(victim)
	await _frames(28)
	_check("physical flaw break launches target into a real WORLD contact", _events_for(&"wall_slam").any(func(event: Dictionary) -> bool: return event.context.get("wall_impact", false) and event.context.target == victim))
	_check("real wall contact detonates the distant remaining physical flaw", remote.health.health < before and fear.status_for(remote).facet_count() == 0)
	var detonations := _events_for(&"fear_flaw_broken").size()
	await _frames(30)
	_check("wall-to-flaw chain cannot recursively generate another cascade", _events_for(&"fear_flaw_broken").size() == detonations)

	# Lethal flaw break transfers launch to nearest surviving neighbor within 6m!
	await _reset(["fear_gaze_pierce", "wrath_blade_sweep", "dual_hysterical_rampage"])
	_wall(Vector3(0, 1.5, 2.6), Vector3(14, 3, .3))
	victim = _enemy(Vector3.ZERO)
	victim.health.health = 1.0
	var neighbor := _enemy(Vector3(2.0, 0, 0.4))
	remote = _enemy(Vector3(14, 0, 0))
	fear = _family("fear")
	fear.apply_panic(victim)
	fear.apply_panic(remote)
	before = remote.health.health
	await _shoot_facet(victim)
	await _frames(32)
	_check("lethal flaw break transfers wall launch to nearby survivor and cascades distant flaw", victim.health.is_dead() and _events_for(&"wall_slam").any(func(e: Dictionary) -> bool: return e.context.get("wall_impact", false) and e.context.target == neighbor) and remote.health.health < before)

	await _reset(["fear_gaze_pierce", "wrath_blade_sweep", "dual_hysterical_rampage"])
	victim = _enemy(Vector3.ZERO)
	remote = _enemy(Vector3(12, 0, 0))
	fear = _family("fear")
	fear.apply_panic(victim)
	fear.apply_panic(remote)
	before = remote.health.health
	await _shoot_facet(victim)
	await _frames(40)
	_check("open-air motion without a wall cannot detonate distant flaws", is_equal_approx(remote.health.health, before) and fear.status_for(remote).facet_count() == 1)

	await _reset(["fear_gaze_pierce", "wrath_blade_sweep", "dual_hysterical_rampage"])
	victim = _enemy(Vector3.ZERO)
	var blocker := _enemy(Vector3(0, 0, 1.2))
	remote = _enemy(Vector3(12, 0, 0))
	fear = _family("fear")
	fear.apply_panic(victim)
	fear.apply_panic(remote)
	before = remote.health.health
	await _shoot_facet(victim)
	await _frames(30)
	_check("enemy-body contact is not promoted to a WORLD wall cascade", _events_for(&"wall_slam").any(func(event: Dictionary) -> bool: return event.context.get("collider") == blocker and not event.context.get("wall_impact", true)) and is_equal_approx(remote.health.health, before) and fear.status_for(remote).facet_count() == 1)

	# Sole Fear core = fear_flash_backstab triggers rampage wall launch via real backstab crit.
	await _reset(["wrath_gun_cannon", "fear_flash_backstab", "dual_hysterical_rampage"])
	_wall(Vector3(0, 1.5, -4.0), Vector3(12, 3, .3))
	var back_target := _enemy(Vector3(0, 0, -2.0))
	back_target.rotation = Vector3.ZERO # Faces -Z; player at -0.5 is behind (+Z).
	_player.global_position = Vector3(0, 0, -0.5)
	await _frames(2, false)
	_player.melee._strike_one(_player.melee.blade_data, _manager.hitbox_of(back_target), _player.global_position + Vector3.UP, Vector3.FORWARD)
	await _frames(28)
	_check("fear_flash_backstab sole core launches backstabbed enemy into a real wall", _events_for(&"wall_slam").any(func(e: Dictionary) -> bool: return e.context.get("wall_impact", false) and e.context.target == back_target))

	# Proc-depth=1 flaw break chain (e.g. parry detonation -> wall_slam at proc_depth=3) still deals non-zero cascade shockwave damage.
	await _reset(["fear_gaze_pierce", "wrath_blade_sweep", "dual_hysterical_rampage"])
	_wall(Vector3(0, 1.5, 2.2), Vector3(12, 3, .3))
	var chained := _enemy(Vector3.ZERO)
	var shock_bystander := _enemy(Vector3(3.2, 0, 1.8))
	fear = _family("fear")
	fear.apply_panic(chained)
	var bystander_before := shock_bystander.health.health
	fear.detonate_all_flaws({"tag": &"fear_parry_detonation", "proc_depth": 1})
	await _frames(28)
	_check("proc_depth=3 wall_slam still deals cascade shockwave damage without exceeding proc_depth cap", shock_bystander.health.health < bystander_before - 20.0)


func _reset(ids: Array = []) -> void:
	_manager.clear()
	for actor in _actors:
		if is_instance_valid(actor):
			actor.queue_free()
	for wall in _walls:
		if is_instance_valid(wall):
			wall.queue_free()
	for projectile in _manager.projectiles():
		projectile.queue_free()
	_actors.clear()
	_walls.clear()
	_events.clear()
	_player.global_position = Vector3.ZERO
	_player.velocity = Vector3.ZERO
	_player.weapon.aiming = false
	_player.weapon.camera.global_position = Vector3(0, 1.6, 0)
	_player.weapon.camera.rotation = Vector3.ZERO
	_player.health.health = 5000.0
	_player.dash.cancel()
	_player.melee.cancel()
	_player.weapon.ammo = 8
	await _frames(2, false)
	for id: String in ids:
		_equip(id)


func _equip(id: String) -> void:
	assert(_cards.has(id), "missing authored card: " + id)
	_manager.equip(_cards[id])


func _eligible(id: String) -> bool:
	return BoonCatalog.eligible(_manager).any(func(card: BoonData) -> bool: return card.id == id)


func _family(name: String) -> Variant:
	return DualBoonManager.family(_manager, name)


func _dual() -> DualBoonManager:
	return _manager.effect_for(preload("res://buffs/dual/dual_boon_manager.gd")) as DualBoonManager


func _record(event: StringName, context: Dictionary) -> void:
	_events.append({"event": event, "context": context.duplicate()})


func _events_for(event: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _events:
		if entry.event == event:
			result.append(entry)
	return result


func _enemy(point: Vector3) -> Enemy:
	var actor := ENEMY_SCENE.instantiate() as Enemy
	(actor.get_node("Health") as Health).max_health = 5000.0
	actor.position = point
	add_child(actor)
	_actors.append(actor)
	return actor


func _shoot_body(enemy: Enemy) -> void:
	var target_point := enemy.global_position + Vector3.UP * 1.0
	var camera := _player.weapon.camera
	var offset := (camera.global_position - target_point)
	if offset.length_squared() < 0.5:
		camera.global_position = target_point + Vector3(0, 0.2, 4.0)
	camera.look_at(target_point)
	await _frames(2, false)
	_player.weapon._shoot_ray(camera.global_position, (target_point - camera.global_position).normalized())


func _shoot_facet(enemy: Enemy) -> void:
	var status: PanicFlawStatus = _family("fear").status_for(enemy)
	var index := 0 if is_instance_valid(status.facets[0]) else 1
	var point := status.facet_position(index)
	var normal := -status.facets[index].global_basis.z.normalized()
	_player.global_position = enemy.global_position + normal * 4.0
	var camera := _player.weapon.camera
	camera.global_position = point + normal * 4.0
	camera.look_at(point)
	await _frames(2, false)
	_player.weapon._shoot_ray(camera.global_position, (point - camera.global_position).normalized())


func _frames(count: int, step_manager := true) -> void:
	for frame in count:
		await get_tree().physics_frame
		if step_manager:
			_manager._physics_process(1.0 / 60.0)


func _floor() -> void:
	var floor := _box(Vector3(0, -.1, 0), Vector3(80, .2, 80))
	add_child(floor)


func _wall(point: Vector3, size: Vector3) -> void:
	var wall := _box(point, size)
	add_child(wall)
	_walls.append(wall)


func _box(point: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	body.position = point
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body


func _check(label: String, condition: bool) -> void:
	print("  [%s] %s" % ["ok" if condition else "FAIL", label])
	if not condition:
		_failed += 1
