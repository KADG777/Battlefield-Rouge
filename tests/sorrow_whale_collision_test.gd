extends Node3D

var checks := 0
var failed := 0
var player: Player
var realm: SorrowRealm
var boss: SorrowMonolith


func _ready() -> void:
	await _run()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(150)
	await get_tree().process_frame
	print("SORROW WHALE COLLISION: %d checks, %d failed" % [checks, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _run() -> void:
	realm = SorrowRealm.new()
	realm.boss_arena = true
	add_child(realm)
	player = preload("res://actors/player/player.tscn").instantiate()
	player.position = Vector3(0.0, 0.05, 12.0)
	add_child(player)
	player.stats.set_modifier(&"test_survival", {
		Stats.MAX_SHIELD: {"mul": 0.0},
		Stats.MAX_HEALTH: {"add": 10000.0 - player.stats.get_value(Stats.MAX_HEALTH)},
	})
	realm.set_player(player)
	boss = preload("res://actors/boss/sorrow_monolith/sorrow_monolith.tscn").instantiate()
	boss.arena = realm
	boss.position = Vector3.ZERO
	add_child(boss)
	boss.rotation.y = 0.0
	boss.action_left = 999.0
	await _frames(4)

	var visual := boss.visual as SorrowMonolithVisual
	_check("whale starts visible and aligned for collision probes",
		visual.whale.visible and is_equal_approx(boss.rotation.y, 0.0) and boss.global_position.length() < 0.05)

	# 1. Front (head / snout): walk and dash straight toward snout at z ~ -5.66.
	var front_z := await _drive_player(Vector3(0.0, 0.08, -8.5), Vector3(0.0, 0.0, 1.0), 10.0, 45, false)
	_check("walking into whale head stops outside snout (z=%.2f <= -4.90)" % front_z.z,
		front_z.z <= -4.90)

	# 2. Side (flank): walk and dash straight into the wide flank at x ~ +2.05, z = -1.0.
	var side_pos := await _drive_player(Vector3(4.6, 0.08, -1.0), Vector3(-1.0, 0.0, 0.0), 10.0, 45, false)
	_check("walking into whale flank stops outside torso width (x=%.2f >= 1.75)" % side_pos.x,
		side_pos.x >= 1.75)

	# 3. Rear / tail peduncle: approach tail body at z = 4.5 from the side.
	var tail_pos := await _drive_player(Vector3(3.2, 0.55, 4.5), Vector3(-1.0, 0.0, 0.0), 9.0, 35, true)
	var tail_inside := _point_inside_whale(tail_pos + Vector3.UP * 0.9)
	_check("approaching whale tail from side deflects outside tail hull (pos=%s, inside=%s)" % [str(tail_pos), str(tail_inside)],
		not tail_inside and tail_pos.x >= 0.35)

	# 4a. Mid-flank horizontal Shift dash straight into widest torso center.
	var mid_dash_pos := await _dash_player(Vector3(4.6, 1.15, -1.5), Vector3(-1.0, 0.0, 0.0), 20)
	_check("mid-height Shift dash stops outside whale flank (x=%.2f >= 1.90)" % mid_dash_pos.x,
		mid_dash_pos.x >= 1.90)

	# 4b. High-altitude Shift dash at y = 2.15 (above old 2.44m capsule top): deflects over back, never enters interior.
	var dash_pos := await _dash_player(Vector3(4.6, 2.15, -1.5), Vector3(-1.0, 0.0, 0.0), 20)
	var dash_inside := _point_inside_whale(dash_pos + Vector3.UP * 0.9)
	_check("high-altitude Shift dash into upper flank does not enter whale interior (pos=%s, inside=%s)" % [str(dash_pos), str(dash_inside)],
		not dash_inside and (dash_pos.x >= 1.35 or dash_pos.y >= 2.85))

	# 5. Aerial pitched dive from above straight into the whale's dorsal back / interior.
	var dive_pos := await _dash_player(Vector3(0.0, 4.8, -2.5), Vector3(0.0, -0.75, 0.66).normalized(), 24)
	_check("pitched aerial dash from above cannot dive inside whale body (y=%.2f >= 2.65 or z=%.2f <= -4.5)" % [dive_pos.y, dive_pos.z],
		dive_pos.y >= 2.65 or dive_pos.z <= -4.5)

	# 6. Existing shootable hitboxes (Head / Torso / Tail) still register rays and multipliers.
	var head_hit := _ray_hitbox(Vector3(0.0, 1.5, -8.5), Vector3(0.0, 1.5, -4.5))
	var torso_hit := _ray_hitbox(Vector3(4.8, 1.5, -1.0), Vector3(0.0, 1.5, -1.0))
	var tail_hit := _ray_hitbox(Vector3(3.5, 1.5, 4.8), Vector3(0.0, 1.5, 4.8))
	_check("weapon rays still hit Head, Torso, and Tail hitboxes unobstructed",
		head_hit == boss.get_node("HeadHitbox")
		and torso_hit == boss.get_node("TorsoHitbox")
		and tail_hit == boss.get_node("TailHitbox"))
	_check("all boss hitboxes stay strictly on CollisionLayers.HITBOXES when surfaced",
		boss._hitboxes.all(func(box: Hitbox): return box.collision_layer == CollisionLayers.HITBOXES))

	var hp_before := boss.health.health
	(head_hit as Hitbox).apply_hit(100.0, player)
	var head_dealt := hp_before - boss.health.health
	hp_before = boss.health.health
	(torso_hit as Hitbox).apply_hit(100.0, player)
	var torso_dealt := hp_before - boss.health.health
	_check("headshot multiplier (1.25x) and torso (1.0x) damage remain intact (head=%.1f, torso=%.1f)" % [head_dealt, torso_dealt],
		is_equal_approx(head_dealt, 125.0) and is_equal_approx(torso_dealt, 100.0))

	# 7. Submerged / hidden state leaves NO phantom air wall.
	boss.setup(player, [])
	boss.action_left = 999.0
	player.recover_from_fall(Vector3(6.5, 0.08, -1.0))
	await _frames(2)
	boss.start_submerge()
	await _frames(26)
	_check("whale is fully submerged and hidden",
		boss.submerged and not visual.whale.visible and boss._hitboxes.all(func(box: Hitbox): return box.collision_layer == CollisionLayers.NONE))
	var pass_pos := await _drive_player(Vector3(4.5, 0.08, -1.0), Vector3(-1.0, 0.0, 0.0), 12.0, 50, false)
	_check("player passes freely through former whale volume when submerged (x=%.2f <= -1.50)" % pass_pos.x,
		pass_pos.x <= -1.50)

	# 8. Breach emergence re-enables solid collision without trapping an overlapping player.
	boss.submerge_left = 0.01
	boss._breach_point = Vector3(0.0, 0.05, 6.0)
	player.recover_from_fall(Vector3(0.0, 0.08, 6.0))
	# Grant temporary shield/invulnerability so breach knockback does not fire,
	# verifying that anti-entrapment alone still clears the player from the whale hull.
	player.health.dash_invulnerable = true
	await _frames(14)
	player.health.dash_invulnerable = false
	var breach_active := boss._breach_elapsed >= SorrowMonolith.BREACH_IMPACT_TIME
	var still_overlapping := _player_overlaps_enemies()
	var breach_ray := _ray_enemies(Vector3(5.0, 2.0, 6.0), Vector3(0.0, 2.0, 6.0))
	var breach_cleared := Vector2(player.global_position.x, player.global_position.z - 6.0).length() >= 1.2 or player.global_position.y >= 2.8
	_check("breaching whale enables solid collision and pushes overlapping player clear (breach=%s, hit=%s, overlap=%s, pos=%s)" % [
		str(breach_active), str(breach_ray != null), str(still_overlapping), str(player.global_position)],
		breach_active and breach_ray != null and not still_overlapping and breach_cleared)

	# Wait for breach to settle and confirm solid collision holds at new location.
	await _frames(45)
	boss.setup(null, [])
	boss.action_left = 999.0
	await _frames(2)
	var settled := boss.global_position
	var side_dir := (boss.global_transform.basis * Vector3.RIGHT).normalized()
	var settled_probe := await _drive_player(settled + side_dir * 4.5 + Vector3.UP * 0.08, -side_dir, 10.0, 40, false)
	var signed_side := (settled_probe - settled).dot(side_dir)
	_check("solid collision remains active after breach settles (signed_side=%.2f >= 1.75)" % signed_side,
		signed_side >= 1.75)

	# 9. Death disables solid collision so no invisible corpse wall remains.
	var death_pos := boss.global_position
	boss.health.apply_damage(boss.health.max_health * 3.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(4)
	var corpse_pass := await _drive_player(death_pos + Vector3(4.5, 0.08, 0.0), Vector3(-1.0, 0.0, 0.0), 12.0, 50, false)
	_check("dead whale leaves no invisible blocking wall (dx=%.2f <= -1.50)" % (corpse_pass.x - death_pos.x),
		corpse_pass.x - death_pos.x <= -1.50)


func _drive_player(start: Vector3, dir: Vector3, speed: float, frames: int, hover: bool) -> Vector3:
	player.recover_from_fall(start)
	player.velocity = Vector3.ZERO
	await _frames(2)
	var unit := dir.normalized()
	for _i in frames:
		if hover:
			player.velocity = unit * speed
			player.move_and_slide()
		else:
			player.velocity.x = unit.x * speed
			player.velocity.z = unit.z * speed
			player.move_and_slide()
		await get_tree().physics_frame
	return player.global_position


func _dash_player(start: Vector3, dir: Vector3, frames: int) -> Vector3:
	player.recover_from_fall(start)
	player.velocity = Vector3.ZERO
	await _frames(2)
	player._on_dash(dir.normalized(), 24.0, 0.30)
	for _i in frames:
		await get_tree().physics_frame
	return player.global_position


func _ray_hitbox(from: Vector3, to: Vector3) -> Object:
	var query := PhysicsRayQueryParameters3D.create(from, to, CollisionLayers.WORLD | CollisionLayers.HITBOXES)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider", null)


func _ray_enemies(from: Vector3, to: Vector3) -> Object:
	var query := PhysicsRayQueryParameters3D.create(from, to, CollisionLayers.ENEMIES)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider", null)


func _point_inside_whale(world_point: Vector3) -> bool:
	var query := PhysicsPointQueryParameters3D.new()
	query.position = world_point
	query.collision_mask = CollisionLayers.ENEMIES
	return not get_world_3d().direct_space_state.intersect_point(query, 1).is_empty()


func _player_overlaps_enemies() -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.72
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3.UP * 0.9)
	query.collision_mask = CollisionLayers.ENEMIES
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
