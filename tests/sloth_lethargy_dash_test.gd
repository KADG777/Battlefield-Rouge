extends Node
## Headless verification for SlothColossus cadence reduction and the signature
## Lethargy Snare -> Forced Shift-Dash Collapse mechanic:
##   1) Attack cadence / recovery intervals are noticeably calmer across P1/P2/Extreme.
##   2) Kind 6 enters natural rotation across close/mid/long ranges without breaking >14m kind 5 anti-camp.
##   3) Lethargy cooldown protects player Shift charge availability even under high boss tempo.
##   4) Under Lethargy heavy slow (0.24x), continuous WASD walking cannot escape the 3.8m collapse seal.
##   5) Under the exact same Lethargy slow, Shift dash keeps full 5.0m speed/distance, breaks Lethargy,
##      clears the 3.8m seal, and takes 0 damage.
##   6) Late Shift dash survives via dash_invulnerable i-frames.
##   7) PR #396 anti-plastic ShaderMaterials, HUD banner visibility, and boss-death cleanup hold.

const SLOTH_ARENA := preload("res://maps/realms/sloth_boss.tscn")

var _checks := 0
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _run()
	Input.action_release("move_right")
	Input.action_release("dash")
	for child in get_children():
		child.free()
	get_tree().paused = false
	await get_tree().process_frame
	OS.delay_msec(150)
	await get_tree().process_frame
	print("SLOTH_LETHARGY_DASH: %s (%d checks, %d failed)" % [
		"ALL PASSED" if _failures == 0 else "FAIL", _checks, _failures
	])
	get_tree().quit(0 if _failures == 0 else 1)


func _run() -> void:
	var room := SLOTH_ARENA.instantiate() as RealmStage
	room.campaign = true
	room.configure_run(0, [], [], 100.0, [])
	add_child(room)
	await _frames(6)

	var boss := room.boss as SlothColossus
	var player := room.player as Player
	var hud := room.hud as RealmHUD
	_check("Sloth boss arena instantiates SlothColossus, Player, and RealmHUD",
		boss != null and player != null and hud != null)
	if boss == null or player == null:
		return

	# Clean shield & disable boss auto-tick while running deterministic checks.
	boss.set_physics_process(false)
	player.stats.set_modifier(&"test_no_shield", {Stats.MAX_SHIELD: {"mul": 0.0}})
	player.health.health = player.health.max_health
	boss.global_position = Vector3(0.0, 0.0, -8.0)

	# 1) Cadence / recovery breather check across P1 / P2 / Extreme vs legacy (0.58/0.50/0.45).
	_check("P1/P2/Extreme recovery constants are significantly calmer than legacy (%.2f/%.2f/%.2f)" % [
		SlothColossus.RECOVERY_PHASE1, SlothColossus.RECOVERY_PHASE2, SlothColossus.RECOVERY_EXTREME
	], SlothColossus.RECOVERY_PHASE1 >= 1.15 and SlothColossus.RECOVERY_PHASE2 >= 0.95 and SlothColossus.RECOVERY_EXTREME >= 0.85)
	_check("P1/P2/Extreme cooldown constants are significantly calmer than legacy (%.2f/%.2f/%.2f)" % [
		SlothColossus.COOLDOWN_PHASE1, SlothColossus.COOLDOWN_PHASE2, SlothColossus.COOLDOWN_EXTREME
	], SlothColossus.COOLDOWN_PHASE1 >= 1.05 and SlothColossus.COOLDOWN_PHASE2 >= 0.90 and SlothColossus.COOLDOWN_EXTREME >= 0.80)

	# Measure real live attack-to-attack wait ticks at 1.0x tempo (legacy was ~35 ticks).
	boss.set_realm_tempo(1.0)
	boss.attack_finished()
	boss.set_physics_process(true)
	var before_attacks := boss.attacks_started
	var wait_ticks := 0
	while boss.attacks_started == before_attacks and wait_ticks < 120:
		await get_tree().physics_frame
		wait_ticks += 1
	boss.set_physics_process(false)
	_clear_attack(boss)
	_check("Live Phase 1 post-attack breather exceeds 1.15s at 1.0x tempo (%d ticks)" % wait_ticks,
		wait_ticks >= 70 and wait_ticks <= 82)

	# 2) Attack rotation check across close (7m), mid (11m), and anti-camp (>14m).
	boss.last_attack_kind = -1
	boss.lethargy_cooldown_left = 0.0
	player.global_position = boss.global_position + Vector3(0.0, 0.0, 7.0)
	await _frames(2)
	_check("Close-range (7m) naturally enters Lethargy Snare (kind 6)", boss._choose_next_attack() == 6)

	player.global_position = boss.global_position + Vector3(0.0, 0.0, 11.5)
	await _frames(2)
	_check("Mid-range (11.5m) naturally enters Lethargy Snare (kind 6)", boss._choose_next_attack() == 6)

	player.global_position = boss.global_position + Vector3(0.0, 0.0, 18.0)
	await _frames(2)
	_check("Long-range (18m) preserves anti-camp kind 5 opener", boss._choose_next_attack() == 5)
	boss.last_attack_kind = 5
	_check("Long-range rotates into kind 6 after anti-camp opener", boss._choose_next_attack() == 6)

	# 3) Walk-only failure case: under Lethargy heavy slow (0.24x), continuous WASD
	# walking away from center CANNOT escape the 3.8m collapse seal.
	player.global_position = Vector3(0.0, 0.1, 4.0)
	player.velocity = Vector3.ZERO
	player.rotation = Vector3.ZERO
	player.health.health = player.health.max_health
	boss.last_attack_kind = -1
	boss.lethargy_cooldown_left = 0.0
	await _frames(8)
	_check("Player grounded before walk-only test", player.is_on_floor())

	_check("Boss starts Lethargy Snare (kind 6)", boss.start_attack(6))
	var collapse: SlothLethargyCollapse = null
	for _i in 65:
		await get_tree().physics_frame
		collapse = _find_collapse(room)
		if collapse != null:
			break
	_check("Kind 6 spawns SlothLethargyCollapse directly on player",
		collapse != null and boss.lethargy_collapses_spawned >= 1)
	if collapse == null:
		return

	await _frames(2)
	_check("Lethargy heavy slow clamps regular move_multiplier to 0.24x without blocking or shortening Shift",
		player.is_lethargic()
		and is_equal_approx(player.realm_effects.move_multiplier, SlothLethargyCollapse.LETHARGY_MOVE_MULTIPLIER)
		and not player.realm_effects.dash_blocked
		and is_equal_approx(player.realm_effects.dash_distance_multiplier, 1.0))

	_check("Collapse visuals use PR #396 ShaderMaterials (no UNSHADED plastic StandardMaterial3D)",
		collapse._seal_disc.material_override is ShaderMaterial
		and collapse._boundary_ring.material_override is ShaderMaterial
		and collapse._timing_halo.material_override is ShaderMaterial
		and collapse._weight_spire.material_override is ShaderMaterial
		and collapse._plumb_line.material_override is ShaderMaterial
		and collapse._foot_anchor.material_override is ShaderMaterial)

	await get_tree().process_frame
	_check("HUD displays restrained Lethargy banner while slow is active",
		hud._lethargy_banner != null and hud._lethargy_banner.visible)

	# Hold continuous right-walk (D) from lock until detonation — NO Shift!
	var center := collapse.global_position
	var hp_before_walk := player.health.health
	Input.action_press("move_right")
	var walk_ticks := 0
	while is_instance_valid(collapse) and not collapse.detonated and walk_ticks < 160:
		await get_tree().physics_frame
		walk_ticks += 1
	Input.action_release("move_right")
	var walk_escape_dist := Vector2(player.global_position.x - center.x, player.global_position.z - center.z).length()
	_check("Under 0.24x Lethargy slow, pure WASD walk only reaches %.2fm (< %.1fm seal) and takes collapse damage (HP %.0f -> %.0f)" % [
		walk_escape_dist, SlothLethargyCollapse.COLLAPSE_RADIUS, hp_before_walk, player.health.health
	], walk_escape_dist < SlothLethargyCollapse.COLLAPSE_RADIUS - 1.5
		and player.health.health < hp_before_walk
		and collapse.hit_player)

	# Wait for kind 6 follow-through to finish and verify Shift-safe cooldown enforcement.
	for _i in 45:
		if not is_instance_valid(boss.active_attack):
			break
		await get_tree().physics_frame
	_check("Kind 6 sets Shift-matched lethargy cooldown (>= %.1fs, got %.2fs)" % [
		SlothColossus.LETHARGY_COOLDOWN_PHASE1, boss.lethargy_cooldown_left
	], is_equal_approx(boss.lethargy_cooldown_left, SlothColossus.LETHARGY_COOLDOWN_PHASE1))
	_check("Boss skips kind 6 while lethargy cooldown is active", boss._choose_next_attack() != 6)

	# Verify lethargy_cooldown_left ticks at real 1.0x rate (not compressed by 1.55x depth tempo).
	boss.set_realm_tempo(1.55)
	var cd_before := boss.lethargy_cooldown_left
	boss.recovery_left = 10.0
	boss.cooldown_left = 10.0
	boss.set_physics_process(true)
	await _frames(60)
	boss.set_physics_process(false)
	var cd_elapsed := cd_before - boss.lethargy_cooldown_left
	_check("Lethargy cooldown resists depth-tempo compression (1.0s elapsed at 1.55x tempo -> %.2fs)" % cd_elapsed,
		cd_elapsed >= 0.85 and cd_elapsed <= 1.15)
	boss.set_realm_tempo(1.0)

	# 4) Shift-dash escape case: under the exact same Lethargy slow, pressing Shift
	# covers full ~5.0m, breaks Lethargy immediately, escapes outside 3.8m, takes 0 damage.
	await _frames(35) # Let prior collapse fade out.
	player.global_position = Vector3(0.0, 0.1, 4.0)
	player.velocity = Vector3.ZERO
	player.rotation = Vector3.ZERO
	player.health.health = player.health.max_health
	boss.lethargy_cooldown_left = 0.0
	boss.last_attack_kind = -1
	await _frames(6)

	_check("Boss triggers second Lethargy Snare (kind 6) for Shift escape test", boss.start_attack(6))
	var collapse2: SlothLethargyCollapse = null
	for _i in 65:
		await get_tree().physics_frame
		collapse2 = _find_live_collapse(room)
		if collapse2 != null:
			break
	_check("Second collapse active and player lethargic before Shift",
		collapse2 != null and player.is_lethargic())
	if collapse2 == null:
		return

	var dash_origin := player.global_position
	var hp_before_dash := player.health.health
	Input.action_press("move_right")
	Input.action_press("dash")
	await _frames(1)
	Input.action_release("dash")
	await _frames(14) # Dash lasts 0.18s (~11 physics ticks).
	Input.action_release("move_right")
	var dash_dist := Vector2(player.global_position.x - dash_origin.x, player.global_position.z - dash_origin.z).length()
	_check("Shift dash under Lethargy keeps full un-slowed distance (%.2fm >= 4.5m)" % dash_dist,
		dash_dist >= 4.5)
	_check("Shift dash immediately breaks Lethargy and restores 1.0x walk speed",
		not player.is_lethargic()
		and is_equal_approx(player.realm_effects.move_multiplier, 1.0)
		and collapse2.broken_by_dash)

	await get_tree().process_frame
	_check("HUD hides Lethargy banner immediately after Shift escape",
		hud._lethargy_banner != null and not hud._lethargy_banner.visible)

	# Wait for collapse2 detonation and confirm 0 damage taken.
	for _i in 120:
		if is_instance_valid(collapse2) and collapse2.detonated:
			break
		await get_tree().physics_frame
	_check("Shift-escaped player clears 3.8m seal and takes 0 collapse damage (HP %.0f)" % player.health.health,
		is_equal_approx(player.health.health, hp_before_dash) and not collapse2.hit_player)

	for _i in 45:
		if not is_instance_valid(boss.active_attack):
			break
		await get_tree().physics_frame

	# 4b) High-tempo kind 2 -> kind 6 transition regression: lingering colossus_ray
	# (dash_distance_multiplier=0.65) must NOT shorten or block Shift during Lethargy.
	await _frames(35)
	player.global_position = Vector3(0.0, 0.1, 4.0)
	player.velocity = Vector3.ZERO
	player.rotation = Vector3.ZERO
	player.health.health = player.health.max_health
	boss.lethargy_cooldown_left = 0.0
	boss.last_attack_kind = -1
	await _frames(6)
	player.set_realm_effect(&"colossus_ray_residual", {
		"duration": 1.2,
		"move_multiplier": 0.45,
		"dash_distance_multiplier": 0.65,
	})
	_check("Lingering ray shortens dash before Lethargy (0.65x)",
		is_equal_approx(player.realm_effects.dash_distance_multiplier, 0.65))
	boss.start_attack(6)
	var collapse_ray: SlothLethargyCollapse = null
	for _i in 65:
		await get_tree().physics_frame
		collapse_ray = _find_live_collapse(room)
		if collapse_ray != null:
			break
	_check("Lethargy overrides lingering ray dash penalty to full 1.0x and unblocked Shift",
		collapse_ray != null
		and player.is_lethargic()
		and not player.realm_effects.dash_blocked
		and is_equal_approx(player.realm_effects.dash_distance_multiplier, 1.0))
	if collapse_ray != null:
		var tap_origin := player.global_position
		var hp_before_tap := player.health.health
		player.dash.try_dash()
		await _frames(14)
		var tap_dist := Vector2(player.global_position.x - tap_origin.x, player.global_position.z - tap_origin.z).length()
		_check("Tap-Shift under Lethargy + residual ray covers full un-slowed distance (%.2fm >= 4.5m)" % tap_dist,
			tap_dist >= 4.5)
		for _i in 120:
			if is_instance_valid(collapse_ray) and collapse_ray.detonated:
				break
			await get_tree().physics_frame
		_check("Tap-Shift clears 3.8m seal with 0 damage despite residual ray (HP %.0f)" % player.health.health,
			is_equal_approx(player.health.health, hp_before_tap) and not collapse_ray.hit_player)
		for _i in 45:
			if not is_instance_valid(boss.active_attack):
				break
			await get_tree().physics_frame
	player.clear_realm_effect(&"colossus_ray_residual")

	# 5) Late Shift i-frame dodge: even inside 3.8m radius right as collapse detonates,
	# dash_invulnerable prevents damage.
	await _frames(35)
	player.global_position = Vector3(0.0, 0.1, 4.0)
	player.velocity = Vector3.ZERO
	player.health.health = player.health.max_health
	boss.lethargy_cooldown_left = 0.0
	boss.last_attack_kind = -1
	await _frames(6)
	boss.start_attack(6)
	var collapse3: SlothLethargyCollapse = null
	for _i in 65:
		await get_tree().physics_frame
		collapse3 = _find_live_collapse(room)
		if collapse3 != null:
			break
	if collapse3 != null:
		# Wait until right before detonation (~1.05s of 1.15s telegraph), then dash in place / toward center.
		for _i in 62:
			if collapse3.detonated:
				break
			await get_tree().physics_frame
		var hp_before_iframe := player.health.health
		player.dash.try_dash()
		for _i in 25:
			if collapse3.detonated:
				break
			await get_tree().physics_frame
		_check("Late Shift dash avoids collapse damage cleanly (HP %.0f)" % player.health.health,
			is_equal_approx(player.health.health, hp_before_iframe) and not collapse3.hit_player)

	# 6) Boss death immediately clears active collapse and player Lethargy.
	_clear_attack(boss)
	await _frames(35)
	player.global_position = Vector3(0.0, 0.1, 4.0)
	boss.lethargy_cooldown_left = 0.0
	boss.last_attack_kind = -1
	boss.start_attack(6)
	var collapse4: SlothLethargyCollapse = null
	for _i in 65:
		await get_tree().physics_frame
		collapse4 = _find_live_collapse(room)
		if collapse4 != null:
			break
	_check("Lethargy active before boss death check", collapse4 != null and player.is_lethargic())
	boss.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(4)
	_check("Boss death immediately frees active collapse and clears player Lethargy",
		not player.is_lethargic() and _find_live_collapse(room) == null)


func _find_collapse(root: Node) -> SlothLethargyCollapse:
	for child in root.get_children():
		if child is SlothLethargyCollapse and not child.is_queued_for_deletion():
			return child as SlothLethargyCollapse
	return null


func _find_live_collapse(root: Node) -> SlothLethargyCollapse:
	for child in root.get_children():
		if child is SlothLethargyCollapse and not child.is_queued_for_deletion() and not (child as SlothLethargyCollapse).detonated:
			return child as SlothLethargyCollapse
	return null


func _clear_attack(boss: SlothColossus) -> void:
	if is_instance_valid(boss.active_attack):
		boss.active_attack.cancel()
	boss.active_attack = null


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
