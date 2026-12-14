extends Node3D

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const SORROW_ENEMY_SCENE := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn")
const MONOLITH_SCENE := preload("res://actors/boss/sorrow_monolith/sorrow_monolith.tscn")

var checks := 0
var failed := 0
var player: Player
var mourner: SorrowRealmEnemy


func _ready() -> void:
	await _run()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(150)
	await get_tree().process_frame
	print("SORROW CRY DODGE: %d checks, %d failed" % [checks, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _run() -> void:
	_build_floor()
	player = PLAYER_SCENE.instantiate() as Player
	player.position = Vector3(0.0, 0.0, 6.0)
	add_child(player)
	player.stats.set_modifier(&"test_no_shield", {
		Stats.MAX_SHIELD: {"mul": 0.0},
		Stats.MAX_HEALTH: {"add": 500.0 - player.stats.get_value(Stats.MAX_HEALTH)},
	})
	player.health.health = player.health.max_health

	mourner = SORROW_ENEMY_SCENE.instantiate() as SorrowRealmEnemy
	mourner.variant = 3
	mourner.position = Vector3(0.0, 0.0, 0.0)
	add_child(mourner)
	mourner.setup(player, [])
	mourner.set_physics_process(false)
	await _frames(4)

	await _test_grounded_hit()
	await _test_shift_dash_iframe()
	await _test_generic_invulnerable()
	await _test_normal_jump_dodge()
	await _test_upward_dash_dodge()
	await _test_height_and_vfx_parity()
	await _test_choking_cry_parity()


func _build_floor() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CollisionLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(shape)
	add_child(floor_body)


func _reset_player(pos: Vector3) -> void:
	_clear_active_waves()
	player.dash.cancel()
	player.health.invulnerable = false
	player.health.dash_invulnerable = false
	player.health.revival_invulnerable = false
	player.health.health = player.health.max_health
	player.realm_effects.clear_all()
	player.velocity = Vector3.ZERO
	player.position = pos
	player.aim_at(mourner.global_position + Vector3(0.0, 1.4, 0.0))
	player.dash._charges = player.dash.max_charges
	player.dash._air_used = 0
	await _frames(4)


func _clear_active_waves() -> void:
	for child in get_children():
		if child is SorrowCry or child is SorrowWaterShear:
			child.queue_free()


func _spawn_pure_cry() -> SorrowCry:
	mourner.lamp_broken = true
	mourner.release_cry()
	for child in get_children():
		if child is SorrowCry and not child.is_queued_for_deletion():
			return child as SorrowCry
	return null


func _test_grounded_hit() -> void:
	await _reset_player(Vector3(0.0, 0.0, 6.0))
	var hp_before := player.health.health
	var cry := _spawn_pure_cry()
	_check("Mourner release_cry spawns SorrowCry", cry != null)
	await _frames(55)
	_check("1. grounded undodged cry deals real HP damage (before=%.1f after=%.1f)" % [hp_before, player.health.health],
		player.health.health <= hp_before - 11.5
		and player.health.last_damage_context.get("tag") == &"sorrow_cry")
	_check("1. grounded undodged cry triggers monochrome and cry debuff",
		is_equal_approx(player.realm_effects.monochrome, 1.0)
		and player.realm_effects.effects.has(mourner.effect_key))


func _test_shift_dash_iframe() -> void:
	await _reset_player(Vector3(0.0, 0.0, 6.0))
	# Aim tangentially (+X) so player stays near r=6.0 while wave sweeps across
	# and genuinely tests i-frames rather than outrunning the ring.
	player.aim_at(player.global_position + Vector3(10.0, 1.4, 0.0))
	var hp_before := player.health.health
	var cry := _spawn_pure_cry()
	var dashed := false
	var saw_iframe_during_crossing := false
	for _i in 75:
		if is_instance_valid(cry) and not dashed and cry.radius >= 4.9:
			dashed = player.dash.try_dash()
		if is_instance_valid(cry) and player.health.dash_invulnerable:
			var flat := (player.global_position - cry.global_position) * Vector3(1.0, 0.0, 1.0)
			if absf(flat.length() - cry.radius) <= 0.8:
				saw_iframe_during_crossing = true
		await _frames(1)
	_check("2a. Shift dash engaged with active i-frame during wave crossing",
		dashed and saw_iframe_during_crossing)
	_check("2a. Shift dash i-frame takes 0 damage and 0 monochrome",
		is_equal_approx(player.health.health, hp_before)
		and is_equal_approx(player.realm_effects.monochrome, 0.0)
		and not player.realm_effects.effects.has(mourner.effect_key))


func _test_generic_invulnerable() -> void:
	await _reset_player(Vector3(0.0, 0.0, 6.0))
	player.health.invulnerable = true
	var hp_before := player.health.health
	var _cry := _spawn_pure_cry()
	await _frames(55)
	_check("2b. generic health.invulnerable takes 0 damage and 0 monochrome",
		is_equal_approx(player.health.health, hp_before)
		and is_equal_approx(player.realm_effects.monochrome, 0.0)
		and not player.realm_effects.effects.has(mourner.effect_key))
	player.health.invulnerable = false


func _test_normal_jump_dodge() -> void:
	await _reset_player(Vector3(0.0, 0.0, 6.0))
	var hp_before := player.health.health
	var cry := _spawn_pure_cry()
	var jumped := false
	var peak_y := 0.0
	var y_at_crossing := 0.0
	for _i in 80:
		if is_instance_valid(cry) and not jumped and cry.radius >= 3.0:
			player.velocity.y = player.jump_velocity * player.realm_effects.jump_multiplier
			jumped = true
		peak_y = maxf(peak_y, player.global_position.y)
		if is_instance_valid(cry) and absf(cry.radius - 6.0) <= 0.25:
			y_at_crossing = maxf(y_at_crossing, player.global_position.y)
		await _frames(1)
	_check("3. normal jump reaches apex above wave clearance (peak=%.2f crossing=%.2f)" % [peak_y, y_at_crossing],
		jumped and peak_y >= 0.85 and y_at_crossing >= 0.72)
	_check("3. normal jump over SorrowCry takes 0 damage and 0 monochrome",
		is_equal_approx(player.health.health, hp_before)
		and is_equal_approx(player.realm_effects.monochrome, 0.0)
		and not player.realm_effects.effects.has(mourner.effect_key))


func _test_upward_dash_dodge() -> void:
	await _reset_player(Vector3(0.0, 0.0, 7.5))
	# Look sharply upward so Shift dashes vertically into the air.
	player.aim_at(player.global_position + Vector3(0.0, 14.0, -1.5))
	var hp_before := player.health.health
	var cry := _spawn_pure_cry()
	var dashed := false
	var airborne_without_iframe_at_crossing := false
	var peak_y := 0.0
	for _i in 90:
		# Trigger upward dash early so 0.18s i-frames expire BEFORE wave arrives at ~0.6s,
		# proving airborne height alone dodges the wave.
		if is_instance_valid(cry) and not dashed and cry.radius >= 1.2:
			dashed = player.dash.try_dash()
		peak_y = maxf(peak_y, player.global_position.y)
		if is_instance_valid(cry):
			var flat_dist := ((player.global_position - cry.global_position) * Vector3(1.0, 0.0, 1.0)).length()
			if absf(flat_dist - cry.radius) <= 0.4 and player.global_position.y >= 0.75 and not player.health.dash_invulnerable:
				airborne_without_iframe_at_crossing = true
		await _frames(1)
	_check("4. upward dash clears wave height after i-frames end (peak=%.2f)" % peak_y,
		dashed and peak_y >= 2.0 and airborne_without_iframe_at_crossing)
	_check("4. upward dash over SorrowCry takes 0 damage and 0 monochrome",
		is_equal_approx(player.health.health, hp_before)
		and is_equal_approx(player.realm_effects.monochrome, 0.0)
		and not player.realm_effects.effects.has(mourner.effect_key))


func _test_height_and_vfx_parity() -> void:
	await _reset_player(Vector3(0.0, 0.0, 12.0))
	var cry := _spawn_pure_cry()
	await _frames(2)
	var jump_apex := (player.jump_velocity * player.jump_velocity) / (2.0 * player.gravity)
	var hit_h_val: Variant = cry.get("hit_height")
	var hit_h := float(hit_h_val) if hit_h_val != null else 999.0
	var wave_node := cry.ring.get_node_or_null("AbyssalCryCurtain") as MeshInstance3D
	var wave_mat := wave_node.material_override as ShaderMaterial if wave_node != null else null
	var base_y := wave_node.global_position.y - cry.global_position.y if wave_node != null else 999.0
	var mist_node := cry.ring.get_node_or_null("CryMistWake") as MeshInstance3D
	var mist_ok := mist_node == null or (mist_node.scale.y <= 0.9 and mist_node.material_override is ShaderMaterial)
	_check("5. SorrowCry hit_height matches WrathShockwave low-wave tier (hit_h=%.2f apex=%.2f)" % [hit_h, jump_apex],
		is_equal_approx(hit_h, 0.7) and hit_h < jump_apex - 0.15)
	_check("5. SorrowCry E-A VFX uses shader material anchored near floor (base_y=%.2f)" % base_y,
		wave_mat != null and wave_mat.shader == EnemyVfxStyle.SHADER_SHOCKWAVE
		and base_y >= 0.0 and base_y <= 0.1 and mist_ok)
	cry.queue_free()
	await _frames(2)


func _test_choking_cry_parity() -> void:
	var boss := MONOLITH_SCENE.instantiate() as SorrowMonolith
	boss.position = Vector3(0.0, 0.0, 0.0)
	add_child(boss)
	boss.setup(player, [])
	boss.set_physics_process(false)
	await _frames(2)

	# ChokingCry + Shift dash i-frame -> 0 monochrome
	await _reset_player(Vector3(0.0, 0.0, 6.0))
	player.aim_at(player.global_position + Vector3(10.0, 1.4, 0.0))
	var pulse_dash := SorrowMonolith.ChokingCry.new()
	pulse_dash.source = boss
	pulse_dash.target = player
	pulse_dash.effect_key = boss.effect_key
	add_child(pulse_dash)
	pulse_dash.global_position = boss.global_position
	var dashed := false
	for _i in 70:
		if is_instance_valid(pulse_dash) and not dashed and pulse_dash.radius >= 4.9:
			dashed = player.dash.try_dash()
		await _frames(1)
	_check("5b. Boss ChokingCry is also dodged by Shift dash i-frame (0 monochrome)",
		dashed and is_equal_approx(player.realm_effects.monochrome, 0.0)
		and not player.realm_effects.effects.has(boss.effect_key))

	# ChokingCry + Normal jump -> 0 monochrome
	await _reset_player(Vector3(0.0, 0.0, 6.0))
	var pulse_jump := SorrowMonolith.ChokingCry.new()
	pulse_jump.source = boss
	pulse_jump.target = player
	pulse_jump.effect_key = boss.effect_key
	add_child(pulse_jump)
	pulse_jump.global_position = boss.global_position
	var jumped := false
	for _i in 75:
		if is_instance_valid(pulse_jump) and not jumped and pulse_jump.radius >= 3.0:
			player.velocity.y = player.jump_velocity
			jumped = true
		await _frames(1)
	_check("5b. Boss ChokingCry is also dodged by normal jump (0 monochrome)",
		jumped and is_equal_approx(player.realm_effects.monochrome, 0.0)
		and not player.realm_effects.effects.has(boss.effect_key))

	# ChokingCry grounded -> lands with boss choking parameters
	await _reset_player(Vector3(0.0, 0.0, 6.0))
	var pulse_hit := SorrowMonolith.ChokingCry.new()
	pulse_hit.source = boss
	pulse_hit.target = player
	pulse_hit.effect_key = boss.effect_key
	add_child(pulse_hit)
	pulse_hit.global_position = boss.global_position
	await _frames(55)
	var choke: Dictionary = player.realm_effects.effects.get(boss.effect_key, {})
	_check("5b. Boss ChokingCry still lands on grounded player with 0.55x reload / 1.6x cooldown",
		is_equal_approx(player.realm_effects.monochrome, 1.0)
		and is_equal_approx(float(choke.get("reload_multiplier", 1.0)), 0.55)
		and is_equal_approx(float(choke.get("cooldown_multiplier", 1.0)), 1.6))

	boss.queue_free()
	await _frames(2)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL: %s" % label)
	else:
		print("PASS: %s" % label)
