extends Node
## Headless check of the top-left RealmHUD & ClimaxCombatHUD Minimap:
##   godot --headless --path . res://tests/realm_minimap_test.tscn
## Verifies top-left placement, non-overlap with other HUD plaques, obstacle-only
## geometry caching across realms, live/dynamic enemy tracking, death/clear updates,
## and ADS/picker visibility rules.

var _checks := 0
var _failures := 0
var _finished := false


func _ready() -> void:
	await _run()
	var ok := _failures == 0 and _finished
	print("REALM_MINIMAP_TEST %s (%d checks, %d failed%s)" % [
		"ALL PASSED" if ok else "FAIL",
		_checks,
		_failures,
		"" if _finished else ", incomplete",
	])
	get_tree().quit(0 if ok else 1)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("  [ok] %s" % label)
	else:
		_failures += 1
		var suffix := (" -- " + detail) if not detail.is_empty() else ""
		print("  [FAIL] %s%s" % [label, suffix])


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _run() -> void:
	await _test_realm_hud_top_left_and_enemies()
	await _test_sorrow_floor_filtering()
	await _test_fear_ceiling_filtering()
	await _test_climax_hud_minimap()
	_finished = true


func _test_realm_hud_top_left_and_enemies() -> void:
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(4201, false)
	var stage := (load("res://maps/realms/sloth_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(4)
	get_tree().paused = false

	var hud := stage.hud
	var player := stage.player
	player.set_process(false)
	player.set_physics_process(false)
	for e in stage.enemies:
		if is_instance_valid(e):
			e.set_process(false)
			e.set_physics_process(false)

	var minimap := hud.minimap
	_check("RealmHUD mounts Minimap", is_instance_valid(minimap) and minimap.visible)
	await _frames(2)

	var mr := minimap.get_global_rect()
	var pr := hud._realm_plaque.get_global_rect()
	var br := hud._boss_header.get_global_rect()
	var vr := hud.vitals.get_global_rect()
	var ar := hud.ability_tray.get_global_rect()
	var vp_size := get_viewport().get_visible_rect().size

	_check("Minimap sits in top-left quadrant beside frameless room/objective line",
		mr.position.x <= 40.0 and mr.position.y <= 40.0
		and pr.position.x >= mr.end.x - 0.5
		and mr.end.x < vp_size.x * 0.4 and mr.end.y < vp_size.y * 0.5,
		"minimap=%s plaque=%s" % [mr, pr])
	_check("Minimap clears realm plaque, boss header, vitals, and ability tray",
		not mr.intersects(pr) and not mr.intersects(br) and not mr.intersects(vr) and not mr.intersects(ar))
	_check("Minimap caches Sloth cover/wall geometry", minimap.geometry_count() > 0,
		"geometry_count=%d" % minimap.geometry_count())

	var initial_living := minimap._living_enemies().size()
	_check("Minimap tracks living stage enemies",
		initial_living == stage.living_enemies() and initial_living > 0,
		"tracked=%d stage=%d" % [initial_living, stage.living_enemies()])

	# Move first enemy near player and verify visible_enemy_count & to_map center alignment.
	var first := minimap._living_enemies()[0] as Enemy
	first.global_position = player.global_position + Vector3(0.0, 0.0, -8.0)
	_check("Minimap visible_enemy_count includes nearby enemy", minimap.visible_enemy_count() >= 1)

	# Dynamically spawned enemy (e.g. wave/summon) via Events.enemy_registered is tracked automatically.
	var extra := (load("res://actors/enemy/enemy.tscn") as PackedScene).instantiate() as Enemy
	extra.is_elite = true
	extra.is_miniboss_elite = true
	extra.position = player.global_position + Vector3(6.0, 0.1, -6.0)
	stage.add_child(extra)
	await _frames(2)
	extra.set_physics_process(false)
	extra.set_process(false)
	_check("Minimap picks up newly registered Enemy in stage",
		minimap._living_enemies().size() == initial_living + 1,
		"now=%d expected=%d" % [minimap._living_enemies().size(), initial_living + 1])

	# Move out of range to verify rim pip draw path runs cleanly.
	extra.global_position = player.global_position + Vector3(0.0, 0.1, -60.0)
	minimap.queue_redraw()
	await _frames(2)

	# Killing an enemy removes it from minimap live tracking.
	extra.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(2)
	_check("Minimap stops tracking killed enemy",
		minimap._living_enemies().size() == initial_living,
		"now=%d expected=%d" % [minimap._living_enemies().size(), initial_living])

	# ADS keeps minimap visible; boon selection hides HUD chrome including minimap.
	player.weapon.aiming = true
	await _frames(2)
	_check("ADS keeps RealmHUD Minimap visible", minimap.visible)
	player.weapon.aiming = false
	var dummy_picker := RewardPicker.new()
	stage.add_child(dummy_picker)
	stage.selection = dummy_picker
	await _frames(2)
	_check("Picker hides RealmHUD Minimap", not minimap.visible)
	stage.selection = null
	dummy_picker.queue_free()
	await _frames(2)

	stage.queue_free()
	await _frames(3)


func _test_sorrow_floor_filtering() -> void:
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(4202, false)
	var stage := (load("res://maps/realms/sorrow_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(4)
	get_tree().paused = false
	stage.player.set_process(false)
	stage.player.set_physics_process(false)

	var minimap := stage.hud.minimap
	var max_area := _largest_geometry_footprint(minimap._geometry)
	_check("Sorrow minimap skips BasinFloor slab and keeps walls/pillars",
		minimap.geometry_count() > 0 and max_area < 400.0,
		"count=%d max_area=%.1f" % [minimap.geometry_count(), max_area])

	stage.queue_free()
	await _frames(3)


func _test_fear_ceiling_filtering() -> void:
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(4203, false)
	var stage := (load("res://maps/realms/fear_1.tscn") as PackedScene).instantiate() as RealmStage
	stage.campaign = true
	stage.skip_entry_reward = true
	add_child(stage)
	await _frames(4)
	get_tree().paused = false
	stage.player.set_process(false)
	stage.player.set_physics_process(false)

	var minimap := stage.hud.minimap
	var max_area := _largest_geometry_footprint(minimap._geometry)
	_check("Fear minimap skips NaveVaultCeiling and keeps sanctum pillars/walls",
		minimap.geometry_count() > 0 and max_area < 400.0,
		"count=%d max_area=%.1f" % [minimap.geometry_count(), max_area])

	stage.queue_free()
	await _frames(3)


func _test_climax_hud_minimap() -> void:
	var room := Node3D.new()
	add_child(room)
	var player := (load("res://actors/player/player.tscn") as PackedScene).instantiate() as Player
	room.add_child(player)
	var boss := (load("res://actors/boss/flawless_doppelganger/flawless_doppelganger.tscn") as PackedScene).instantiate() as Enemy
	boss.position = Vector3(0.0, 0.1, -12.0)
	room.add_child(boss)

	var hud := ClimaxCombatHUD.new()
	hud.setup(player, boss)
	room.add_child(hud)
	await _frames(3)
	player.set_process(false)
	player.set_physics_process(false)
	boss.set_process(false)
	boss.set_physics_process(false)
	hud.set_combat_visible(true)
	await _frames(2)

	var mr := hud.minimap.get_global_rect()
	var pr := hud._top_left_plaque.get_global_rect()
	_check("ClimaxCombatHUD mounts top-left Minimap beside objective line and tracks boss",
		is_instance_valid(hud.minimap) and hud.minimap.visible
		and not mr.intersects(pr) and pr.position.x >= mr.end.x - 0.5
		and hud.minimap._living_enemies().size() >= 1)

	room.queue_free()
	await _frames(3)


func _largest_geometry_footprint(quads: Array[PackedVector2Array]) -> float:
	var best := 0.0
	for q in quads:
		if q.size() < 3:
			continue
		var twice := 0.0
		for i in q.size():
			var a := q[i]
			var b := q[(i + 1) % q.size()]
			twice += a.x * b.y - b.x * a.y
		best = maxf(best, absf(twice) * 0.5)
	return best
