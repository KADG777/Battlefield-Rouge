extends Node3D
## Comprehensive headless verification for M5-2:
## 5 weapons x 3 aspects (15 aspects), MetaProgressionStore atomic persistence &
## v2 compatibility, all 10 new aspect mechanics across ranks 1-3, orthogonality
## with Lv1-5 & M3 Hammers, material skinning, and StasisHub WeaponArmory UI.

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const HUB_SCENE := preload("res://levels/stasis_hub/stasis_hub.tscn")

var _checks := 0
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.create_timer(90).timeout.connect(func():
		push_error("M5_WEAPON_ASPECTS_TEST TIMEOUT")
		tree.quit(2)
	)

	await _test_catalog_integrity()
	await _test_meta_persistence_and_atomicity()
	await _test_pistol_aspects()
	await _test_rifle_aspects()
	await _test_shotgun_aspects()
	await _test_gatling_aspects()
	await _test_laser_aspects()
	await _test_orthogonality_lv_and_hammers()
	await _test_hub_armory_aspects_ui_and_materials()

	tree.paused = false
	for child in get_children():
		child.queue_free()
	await _frames(2)
	print("M5_WEAPON_ASPECTS_TEST: %d checks, %d failures" % [_checks, _failures])
	tree.quit(1 if _failures > 0 else 0)


func _check(label: String, cond: bool, detail: String = "") -> bool:
	_checks += 1
	if cond:
		print("PASS %s" % label)
		return true
	_failures += 1
	printerr("FAIL %s%s" % [label, "" if detail.is_empty() else " :: " + detail])
	return false


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _physics_frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _test_catalog_integrity() -> void:
	var all_specs := WeaponAspectCatalog.all()
	_check("catalog defines exact 15 aspects (5 weapons x 3)", all_specs.size() == 15)
	_check("default_unlocked_ids returns exact 5 original aspects", WeaponAspectCatalog.default_unlocked_ids().size() == 5)
	for wid in WeaponCatalog.IDS:
		var w_specs := WeaponAspectCatalog.aspects_for_weapon(wid)
		_check("weapon %s has exact 3 aspects (original + pride + resonance)" % wid,
			w_specs.size() == 3
			and w_specs[0].kind == WeaponAspectCatalog.KIND_ORIGINAL and w_specs[0].unlock_anchor_cost == 0
			and w_specs[1].kind == WeaponAspectCatalog.KIND_PRIDE and w_specs[1].unlock_anchor_cost == 2
			and w_specs[2].kind == WeaponAspectCatalog.KIND_RESONANCE and w_specs[2].unlock_anchor_cost == 3
			and w_specs[1].rank_values.size() == 3 and w_specs[2].rank_values.size() == 3)


func _test_meta_persistence_and_atomicity() -> void:
	var path := "user://m5_aspects_test_%d.json" % Time.get_ticks_usec()
	var store := MetaProgressionStore.new()
	store.override_path = path
	add_child(store)

	_check("fresh store defaults every weapon to its original aspect at rank 1",
		store.get_equipped_aspect("obsidian_pistol") == "pistol_original"
		and store.get_equipped_aspect("laser") == "laser_original"
		and store.is_aspect_unlocked("pistol_original")
		and not store.is_aspect_unlocked("pistol_duelist")
		and store.get_aspect_rank("pistol_original") == 1
		and store.get_aspect_rank("pistol_duelist") == 0)

	# Insufficient anchors fails without mutating
	_check("unlock_aspect fails without anchors and leaves balance intact",
		not store.unlock_aspect("pistol_duelist")
		and store.reality_anchors == 0
		and not store.is_aspect_unlocked("pistol_duelist"))

	# Fund wallet: 200 will + 30 anchors
	store.settle_run("m5-2-seed", 200, 30)
	# Cannot unlock aspect for locked weapon
	_check("unlock_aspect rejects locked weapon without spending anchors",
		not store.unlock_aspect("laser_refractor")
		and store.reality_anchors == 30)

	# Unlock Pride aspect (2 anchors) and Resonance aspect (3 anchors) on pistol
	_check("unlocking pistol_duelist deducts exact 2 anchors and sets rank 1",
		store.unlock_aspect("pistol_duelist")
		and store.reality_anchors == 28
		and store.is_aspect_unlocked("pistol_duelist")
		and store.get_aspect_rank("pistol_duelist") == 1)
	_check("unlocking pistol_split_eye deducts exact 3 anchors and sets rank 1",
		store.unlock_aspect("pistol_split_eye")
		and store.reality_anchors == 25
		and store.is_aspect_unlocked("pistol_split_eye")
		and store.get_aspect_rank("pistol_split_eye") == 1)

	# Upgrade pistol_duelist 1 -> 2 -> 3, reject 3 -> 4
	var cost_1_2 := WeaponAspectCatalog.upgrade_cost("pistol_duelist", 1)
	var cost_2_3 := WeaponAspectCatalog.upgrade_cost("pistol_duelist", 2)
	_check("upgrading pistol_duelist rank 1->2->3 deducts exact catalog costs",
		store.upgrade_aspect("pistol_duelist")
		and store.get_aspect_rank("pistol_duelist") == 2
		and store.upgrade_aspect("pistol_duelist")
		and store.get_aspect_rank("pistol_duelist") == 3
		and store.reality_anchors == 25 - cost_1_2 - cost_2_3)
	var anchors_at_cap := store.reality_anchors
	_check("rank 3 cap rejects further upgrade without spending anchors",
		not store.upgrade_aspect("pistol_duelist")
		and store.get_aspect_rank("pistol_duelist") == 3
		and store.reality_anchors == anchors_at_cap)

	# Equip aspect & reject mismatched weapon
	_check("equip_aspect succeeds for matching weapon and rejects cross-weapon mismatch",
		store.equip_aspect("obsidian_pistol", "pistol_duelist")
		and store.get_equipped_aspect("obsidian_pistol") == "pistol_duelist"
		and not store.equip_aspect("rifle", "pistol_duelist"))

	# Cold reload persistence
	var cold := MetaProgressionStore.new()
	cold.override_path = path
	add_child(cold)
	_check("cold reload preserves unlocked_aspects, equipped_aspects, aspect_ranks, and anchors",
		cold.is_aspect_unlocked("pistol_duelist")
		and cold.is_aspect_unlocked("pistol_split_eye")
		and cold.get_equipped_aspect("obsidian_pistol") == "pistol_duelist"
		and cold.get_aspect_rank("pistol_duelist") == 3
		and cold.reality_anchors == anchors_at_cap)
	cold.queue_free()

	# Atomic rollback on save failure (regular file used as parent directory barrier; cross-platform)
	var barrier := "user://m5_aspects_barrier_%d" % Time.get_ticks_usec()
	var bf := FileAccess.open(barrier, FileAccess.WRITE)
	bf.store_string("barrier")
	bf.close()
	var bad_store := MetaProgressionStore.new()
	bad_store.override_path = path
	add_child(bad_store)
	bad_store.unlock_weapon("laser")
	var anchors_before_fail := bad_store.reality_anchors
	bad_store.override_path = barrier + "/cannot-save.json"
	_check("atomic rollback preserves anchors and aspect state when save() fails",
		not bad_store.unlock_aspect("laser_refractor")
		and bad_store.reality_anchors == anchors_before_fail
		and not bad_store.is_aspect_unlocked("laser_refractor"))
	bad_store.queue_free()

	# Legacy M5-1 v2 save compatibility (checksummed v2 payload without aspect keys)
	var v2_path := "user://m5_aspects_legacy_v2_%d.json" % Time.get_ticks_usec()
	var legacy_payload := store._payload()
	legacy_payload.erase("unlocked_aspects")
	legacy_payload.erase("equipped_aspects")
	legacy_payload.erase("aspect_ranks")
	var f := FileAccess.open(v2_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"payload": legacy_payload, "checksum": store._checksum(legacy_payload)}))
	f.close()
	var compat := MetaProgressionStore.new()
	compat.override_path = v2_path
	add_child(compat)
	_check("M4/M5-1 v2 save without aspect fields loads cleanly with default originals",
		compat.load_status == "loaded"
		and compat.get_equipped_aspect("obsidian_pistol") == "pistol_original"
		and compat.is_aspect_unlocked("laser_original"))
	compat.queue_free()

	# Tampered aspect payload rejected (even with valid checksum!)
	var tamper_path := "user://m5_aspects_tamper_%d.json" % Time.get_ticks_usec()
	var tampered := store._payload()
	tampered["aspect_ranks"] = {"pistol_duelist": 9}
	var tf := FileAccess.open(tamper_path, FileAccess.WRITE)
	tf.store_string(JSON.stringify({"payload": tampered, "checksum": store._checksum(tampered)}))
	tf.close()
	var tstore := MetaProgressionStore.new()
	tstore.override_path = tamper_path
	add_child(tstore)
	_check("tampered aspect rank (>3) is rejected into read-only invalid mode",
		tstore.load_status == "invalid"
		and not tstore.unlock_aspect("pistol_split_eye"))
	tstore.queue_free()

	store.queue_free()
	for p in [path, path + ".bak", barrier, v2_path, tamper_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	await _frames(2)


func _spawn_combat_rig(weapon_id: String, aspect_id: String, rank: int = 1, level: int = 1) -> Player:
	var p := PLAYER_SCENE.instantiate() as Player
	p.combat_enabled = true
	add_child(p)
	p.global_position = Vector3.ZERO
	p.set_physics_process(false)
	p.weapon.set_process(false)
	p.equip_weapon(weapon_id, level, aspect_id, rank)
	p.weapon.trigger_enabled = true
	p.weapon.ammo = p.weapon.magazine_capacity()
	return p


func _spawn_dummy(pos: Vector3, max_hp: float = 1000.0, shield_pts: float = 0.0, body_node := false) -> Dictionary:
	var root: Node3D = CharacterBody3D.new() if body_node else Node3D.new()
	if body_node:
		var cb := root as CharacterBody3D
		cb.collision_layer = CollisionLayers.ENEMIES
		cb.collision_mask = CollisionLayers.WORLD
		var cshape := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.45
		cap.height = 1.8
		cshape.shape = cap
		cshape.position = Vector3(0.0, 0.9, 0.0)
		cb.add_child(cshape)
	root.position = pos
	var health := Health.new()
	health.name = "Health"
	health.team = 1
	health.max_health = max_hp
	health.health = max_hp
	health.max_shield = shield_pts
	health.shield_points = shield_pts
	root.add_child(health)

	var hitbox := Hitbox.new()
	hitbox.name = "BodyHitbox"
	hitbox.body_part = Hitbox.BodyPart.BODY
	hitbox.position = Vector3(0.0, 1.2, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.4, 2.2, 1.4)
	shape.shape = box
	hitbox.add_child(shape)
	root.add_child(hitbox)
	add_child(root)
	return {"node": root, "health": health, "hitbox": hitbox}


func _aim_player_at(p: Player, world_point: Vector3) -> void:
	var cam := p.weapon.camera
	cam.look_at(world_point, Vector3.UP)


func _test_pistol_aspects() -> void:
	# 1. Original baseline
	var p := _spawn_combat_rig("obsidian_pistol", "pistol_original", 1)
	var dummy := _spawn_dummy(Vector3(0, 0, -10), 1000.0)
	await _physics_frames(2)
	_aim_player_at(p, Vector3(0, 1.4, -10))
	var base_hp_before := (dummy.health as Health).health
	p.weapon.try_fire()
	var base_dmg := base_hp_before - (dummy.health as Health).health
	_check("Pistol Original deals clean baseline shot damage", base_dmg > 10.0)

	# 2. Pistol Duelist (Pride): Rank 1/2/3 = 1.4x / 1.6x / 1.8x after reload or ability switch
	var expected_muls: Array[float] = [1.4, 1.6, 1.8]
	for r in [1, 2, 3]:
		p.equip_weapon("obsidian_pistol", 1, "pistol_duelist", r)
		p.weapon._cooldown = 0.0
		p.weapon.ammo = p.weapon.magazine_capacity()
		p.weapon._aspect(&"reload_finished", {"weapon": p.weapon})
		var hp0 := (dummy.health as Health).health
		p.weapon.try_fire()
		var crit_dmg := hp0 - (dummy.health as Health).health
		var ratio := crit_dmg / maxf(base_dmg, 0.01)
		_check("Pistol Duelist Rank %d reload-primed shot deals exact %.1fx damage" % [r, expected_muls[r - 1]],
			absf(ratio - expected_muls[r - 1]) < 0.03,
			"got %.3f expected %.3f" % [ratio, expected_muls[r - 1]])
		# Second shot is NOT primed
		p.weapon._cooldown = 0.0
		var hp1 := (dummy.health as Health).health
		p.weapon.try_fire()
		var follow_dmg := hp1 - (dummy.health as Health).health
		_check("Pistol Duelist Rank %d consumes prime on first shot (second shot returns to 1.0x)" % r,
			absf(follow_dmg - base_dmg) < 0.5)

	# Ability switch (melee) also primes Duelist
	p.weapon.set_melee_active(true)
	_check("Pistol Duelist primes immediately on ability switch (melee)",
		bool(p.weapon.get_aspect_state().get("duelist_primed", false)))
	p.weapon.set_melee_active(false)

	# 3. Pistol Split-Eye (Fear): fan-fire auto-locks off-center PanicFlaw enemy & reduces PULSE CD 0.6/0.9/1.2s
	var side_dummy := _spawn_dummy(Vector3(3.0, 0, -10), 2000.0)
	var panic := PanicFlawStatus.new()
	panic.name = "PanicFlawStatus"
	panic.actor = side_dummy.node
	panic.health = side_dummy.health
	side_dummy.node.add_child(panic)
	panic.apply(10.0, true, 1)
	await _physics_frames(2)

	var expected_cdr: Array[float] = [0.6, 0.9, 1.2]
	for r in [1, 2, 3]:
		p.equip_weapon("obsidian_pistol", 1, "pistol_split_eye", r)
		p.weapon._cooldown = 0.0
		p.weapon._state = Weapon.ActionState.IDLE
		p.weapon.ammo = p.weapon.magazine_capacity()
		p.boons.pulse_cooldown_duration = 8.0
		p.boons.pulse_cooldown_remaining = 8.0
		# Aim straight ahead (0, 1.4, -10), while marked enemy is off-center at x=+3.0 (~16.7 deg off!)
		_aim_player_at(p, Vector3(0.0, 1.4, -10.0))
		var hp_before := (side_dummy.health as Health).health
		p.weapon.try_fan_hammer()
		var cd_reduced := 8.0 - p.boons.pulse_cooldown_remaining
		var hit_marked := (side_dummy.health as Health).health < hp_before
		_check("Pistol Split-Eye Rank %d locks off-center panic target and reduces PULSE CD by %.1fs" % [r, expected_cdr[r - 1]],
			hit_marked and absf(cd_reduced - expected_cdr[r - 1]) < 0.02,
			"hit=%s cdr=%.3f" % [str(hit_marked), cd_reduced])
		p.weapon._end_fan_hammer()

	side_dummy.node.queue_free()
	dummy.node.queue_free()
	p.queue_free()
	await _frames(2)


func _test_rifle_aspects() -> void:
	var p := _spawn_combat_rig("rifle", "rifle_original", 1)
	var dummy := _spawn_dummy(Vector3(0, 0, -10), 5000.0)
	await _physics_frames(2)
	_aim_player_at(p, Vector3(0, 1.4, -10))

	var hp0 := (dummy.health as Health).health
	p.weapon.try_fire()
	var base_dmg := hp0 - (dummy.health as Health).health
	_check("Rifle Original deals baseline shot damage", base_dmg > 5.0)

	# Rifle Metronome (Pride): 0.22s beat stacks to 10 (+4%/+6%/+8% per stack) & zero recoil; burst/timeout resets
	p.stats.set_modifier(&"test_no_crit", {Stats.CRIT_CHANCE: {"add": -1.0}})
	var per_stack_vals: Array[float] = [0.04, 0.06, 0.08]
	for r in [1, 2, 3]:
		p.equip_weapon("rifle", 1, "rifle_metronome", r)
		p.weapon.aspect_behaviors.reset_runtime_state()
		p.weapon.ammo = p.weapon.magazine_capacity()
		var recoil_events := [0]
		var cb := func(_pi: float, _ya: float, _m: float): recoil_events[0] += 1
		p.weapon.recoil.connect(cb)

		var last_dmg := 0.0
		for tap in 10:
			if tap > 0:
				p.weapon.aspect_behaviors.step_aspect(0.22)
			p.weapon._cooldown = 0.0
			var h_before := (dummy.health as Health).health
			p.weapon.try_fire()
			last_dmg = h_before - (dummy.health as Health).health
		p.weapon.recoil.disconnect(cb)

		var expected_10 := base_dmg * (1.0 + per_stack_vals[r - 1] * 10.0)
		_check("Rifle Metronome Rank %d reaches 10 stacks with zero recoil and +%.0f%% damage" % [r, per_stack_vals[r - 1] * 1000.0],
			p.weapon.aspect_behaviors.metronome_stacks == 10
			and recoil_events[0] == 0
			and absf(last_dmg - expected_10) < 0.8,
			"stacks=%d recoil=%d dmg=%.2f exp=%.2f" % [p.weapon.aspect_behaviors.metronome_stacks, recoil_events[0], last_dmg, expected_10])
	p.stats.remove_modifier(&"test_no_crit")

	# Rapid burst (<0.16s) resets Metronome stacks to 0
	p.weapon.aspect_behaviors.step_aspect(0.08)
	p.weapon._cooldown = 0.0
	p.weapon.try_fire()
	_check("Rifle Metronome rapid burst (<0.16s) resets stacks to 0",
		p.weapon.aspect_behaviors.metronome_stacks == 0)

	# Timeout (>0.55s) resets Metronome stacks to 0
	p.weapon.aspect_behaviors.step_aspect(0.60)
	p.weapon._cooldown = 0.0
	p.weapon.try_fire()
	_check("Rifle Metronome builds stack 1 on fresh tap after idle", p.weapon.aspect_behaviors.metronome_stacks == 1)
	p.weapon.aspect_behaviors.step_aspect(0.60)
	_check("Rifle Metronome timeout (>0.55s) resets stacks to 0", p.weapon.aspect_behaviors.metronome_stacks == 0)

	# Rifle Ember (Wrath): last 6 rounds knockback + wall slam triggers 1.3x / 1.5x / 1.7x AoE blast
	var wall := StaticBody3D.new()
	wall.collision_layer = CollisionLayers.WORLD
	wall.collision_mask = 0
	wall.position = Vector3(0, 2.0, -12.2)
	var ws := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(12.0, 6.0, 0.8)
	ws.shape = wb
	wall.add_child(ws)
	add_child(wall)

	var bystander := _spawn_dummy(Vector3(2.2, 0.0, -11.2), 1000.0)
	await _physics_frames(2)

	var ember_muls: Array[float] = [1.3, 1.5, 1.7]
	for r in [1, 2, 3]:
		p.equip_weapon("rifle", 1, "rifle_ember", r)
		p.weapon.ammo = 6
		var slammed := [false]
		var slam_cb := func(_pos: Vector3, _cnt: int): slammed[0] = true
		p.weapon.aspect_behaviors.ember_slam_detonated.connect(slam_cb)
		var b_hp_before := (bystander.health as Health).health
		# Simulate wall-slam detonation directly through the Ember SpiteStatus pipeline (real WORLD wall collider)
		p.weapon.aspect_behaviors._on_ember_wall_slammed({
			"position": Vector3(0.0, 1.0, -11.5),
			"collider": wall,
			"base_damage": base_dmg,
			"blast_mul": WeaponAspectCatalog.rank_value("rifle_ember", r),
			"source": p,
		})
		p.weapon.aspect_behaviors.ember_slam_detonated.disconnect(slam_cb)
		var aoe_dealt := b_hp_before - (bystander.health as Health).health
		var exp_aoe := base_dmg * ember_muls[r - 1]
		_check("Rifle Ember Rank %d wall-slam AoE blast deals exact %.1fx damage to nearby enemy" % [r, ember_muls[r - 1]],
			slammed[0] and absf(aoe_dealt - exp_aoe) < 0.6,
			"dealt=%.2f exp=%.2f" % [aoe_dealt, exp_aoe])

	# R1 P1#5: Enemy-to-enemy collision must NOT trigger wall-slam explosion
	var other_enemy := _spawn_dummy(Vector3(1.0, 0.0, -11.0), 1000.0, 0.0, true)
	var b_hp_e2e := (bystander.health as Health).health
	p.weapon.aspect_behaviors._on_ember_wall_slammed({
		"position": Vector3(0.0, 1.0, -11.0),
		"collider": other_enemy.node,
		"base_damage": base_dmg,
		"blast_mul": 1.7,
		"source": p,
	})
	_check("R1 P1#5: Rifle Ember ignores enemy-to-enemy slam (requires WORLD wall)",
		is_equal_approx((bystander.health as Health).health, b_hp_e2e))
	other_enemy.node.queue_free()

	# Verify last 6 rounds flag triggers only when ammo <= 6
	p.weapon.ammo = 10
	var ctx_high := {"weapon": p.weapon}
	p.weapon._aspect(&"fire_before", ctx_high)
	p.weapon.ammo = 6
	var ctx_low := {"weapon": p.weapon}
	p.weapon._aspect(&"fire_before", ctx_low)
	_check("Rifle Ember activates only on last 6 rounds (ammo <= 6)",
		not bool(ctx_high.get("ember_round", false)) and bool(ctx_low.get("ember_round", false)))

	wall.queue_free()
	bystander.node.queue_free()
	dummy.node.queue_free()
	p.queue_free()
	await _frames(2)


func _test_shotgun_aspects() -> void:
	var p := _spawn_combat_rig("shotgun", "shotgun_original", 1)
	var shielded := _spawn_dummy(Vector3(0, 0, -6.0), 1000.0, 300.0)
	await _physics_frames(2)
	_aim_player_at(p, Vector3(0, 1.4, -6.0))

	# Baseline original shot hits shield first (HP stays 1000.0)
	p.weapon.try_fire()
	var orig_shield_dmg := 300.0 - (shielded.health as Health).shield_points
	_check("Shotgun Original hits crystal shield before HP",
		orig_shield_dmg > 10.0 and is_equal_approx((shielded.health as Health).health, 1000.0))

	# Shotgun Judgment Hammer (Pride): ADS lock 0.35s marks target, bypasses crystal shield & +15/25/35% dmg
	var bonus_vals: Array[float] = [0.15, 0.25, 0.35]
	for r in [1, 2, 3]:
		p.equip_weapon("shotgun", 1, "shotgun_judgment", r)
		p.weapon.aspect_behaviors.reset_runtime_state()
		(shielded.health as Health).health = 1000.0
		(shielded.health as Health).shield_points = 300.0
		p.weapon.aiming = true
		p.weapon.aspect_behaviors.step_aspect(0.20)
		_check("Shotgun Judgment Rank %d does not mark before 0.35s ADS lock" % r,
			not p.weapon.aspect_behaviors.is_target_judgment_marked(shielded.node))
		p.weapon.aspect_behaviors.step_aspect(0.20)
		_check("Shotgun Judgment Rank %d applies Calibration Mark at >=0.35s ADS lock" % r,
			p.weapon.aspect_behaviors.is_target_judgment_marked(shielded.node))

		# Direct deterministic single-ray verification for exact multiplier + shield bypass
		var ctx := {
			"target": shielded.node,
			"damage": 100.0,
			"shot_flags": {},
		}
		p.weapon._aspect(&"hit_before", ctx)
		var hp_before := (shielded.health as Health).health
		var sh_before := (shielded.health as Health).shield_points
		(shielded.health as Health).apply_damage(float(ctx["damage"]), Hitbox.BodyPart.BODY, p, ctx)
		var hp_dealt := hp_before - (shielded.health as Health).health
		var sh_dealt := sh_before - (shielded.health as Health).shield_points
		var exp_hp := 100.0 * (1.0 + bonus_vals[r - 1])
		_check("Shotgun Judgment Rank %d bypasses crystal shield and deals +%.0f%% damage directly to HP" % [r, bonus_vals[r - 1] * 100.0],
			bool(ctx.get("ignore_crystal_shield", false))
			and is_equal_approx(sh_dealt, 0.0)
			and absf(hp_dealt - exp_hp) < 0.1,
			"hp_dealt=%.2f sh_dealt=%.2f exp=%.2f" % [hp_dealt, sh_dealt, exp_hp])

	# Shotgun Stasis (Sloth): firing slows forward enemy projectiles by 65% (0.35x) for 1.2/1.6/2.0s
	var stasis_durs: Array[float] = [1.2, 1.6, 2.0]
	for r in [1, 2, 3]:
		p.equip_weapon("shotgun", 1, "shotgun_stasis", r)
		p.weapon._cooldown = 0.0
		p.weapon.ammo = p.weapon.magazine_capacity()
		var proj := Projectile.spawn(self, Vector3(0.0, 1.2, -2.0), Vector3(0, 0, 1), shielded.node, 15.0, 18.0, [] as Array[RID])
		proj.set_physics_process(false)
		await _frames(1)
		_aim_player_at(p, Vector3(0, 1.2, -6.0))
		# R1 P1#6: Coexisting Sloth Time-Lag field (0.8x) must not overwrite Shotgun Stasis 0.35x slow
		p.boons.set_projectile_scale(proj, &"sloth_time_field", 0.8, 5.0)
		p.weapon.try_fire()
		var slowed_scale := proj.boon_time_scale
		p.boons._tick_statuses(p.boons._projectile_statuses, stasis_durs[r - 1] - 0.1, true)
		var still_slowed := proj.boon_time_scale
		p.boons._tick_statuses(p.boons._projectile_statuses, 0.2, true)
		var restored_scale := proj.boon_time_scale
		_check("Shotgun Stasis Rank %d slows enemy bullet to 0.35x for %.1fs under Sloth 0.8x field then restores 0.8x" % [r, stasis_durs[r - 1]],
			absf(slowed_scale - 0.35) < 0.01
			and absf(still_slowed - 0.35) < 0.01
			and absf(restored_scale - 0.8) < 0.01,
			"slow=%.2f mid=%.2f end=%.2f" % [slowed_scale, still_slowed, restored_scale])
		proj.queue_free()

	shielded.node.queue_free()
	p.queue_free()
	await _frames(2)


func _test_gatling_aspects() -> void:
	var p := _spawn_combat_rig("gatling", "gatling_thermostat", 1)
	p.weapon.spin_progress = 1.0
	await _physics_frames(2)

	# Verify diegetic gauge mounted on Gatling view
	_check("Gatling Thermostat mounts diegetic AspectThermostatGauge on weapon view",
		p.weapon._view.get_node_or_null(WeaponAspectVisuals.THERMOSTAT_GAUGE_NAME) != null)

	# Outside golden zone (30% heat): consumes 1 ammo
	p.weapon.overheat_heat = 0.30
	p.weapon.ammo = 60
	p.weapon._cooldown = 0.0
	p.weapon.try_fire()
	var normal_cd := p.weapon._cooldown
	_check("Gatling Thermostat at 30% heat consumes 1 ammo normally", p.weapon.ammo == 59)

	# Inside 45%-75% golden zone: 0 ammo consumed & fire rate +12% / +18% / +24%
	var rate_bonuses: Array[float] = [0.12, 0.18, 0.24]
	for r in [1, 2, 3]:
		p.equip_weapon("gatling", 1, "gatling_thermostat", r)
		p.weapon.spin_progress = 1.0
		p.weapon.overheat_heat = 0.60
		p.weapon.ammo = 60
		p.weapon._cooldown = 0.0
		p.weapon.try_fire()
		var expected_cd := normal_cd / (1.0 + rate_bonuses[r - 1])
		_check("Gatling Thermostat Rank %d in 45%%-75%% zone spends 0 ammo and boosts fire rate +%.0f%%" % [r, rate_bonuses[r - 1] * 100.0],
			p.weapon.ammo == 60 and absf(p.weapon._cooldown - expected_cd) < 0.002,
			"ammo=%d cd=%.4f exp=%.4f" % [p.weapon.ammo, p.weapon._cooldown, expected_cd])

	# Gatling Surge (Sorrow): every 15 shots erupts 6m water curtain clearing bullets & splashing 60/85/110
	var near_enemy := _spawn_dummy(Vector3(0, 0, -4.5), 1000.0)
	var far_enemy := _spawn_dummy(Vector3(0, 0, -10.5), 1000.0)
	await _physics_frames(2)

	var surge_dmgs: Array[float] = [60.0, 85.0, 110.0]
	for r in [1, 2, 3]:
		p.equip_weapon("gatling", 1, "gatling_surge", r)
		p.weapon.aspect_behaviors.reset_runtime_state()
		p.weapon.spin_progress = 1.0
		p.weapon.ammo = 90
		(near_enemy.health as Health).health = 1000.0
		(far_enemy.health as Health).health = 1000.0
		_aim_player_at(p, Vector3(0, 30.0, -4.0)) # Aim high overhead so gatling spread never clips near_enemy

		var near_proj := Projectile.spawn(self, Vector3(0, 1.2, -3.5), Vector3(0, 0, 1), near_enemy.node, 15.0, 18.0, [] as Array[RID])
		var far_proj := Projectile.spawn(self, Vector3(0, 1.2, -9.5), Vector3(0, 0, 1), far_enemy.node, 15.0, 18.0, [] as Array[RID])
		near_proj.set_physics_process(false)
		far_proj.set_physics_process(false)
		await _frames(1)

		for _s in 14:
			p.weapon._cooldown = 0.0
			p.weapon.overheat_heat = 0.0
			p.weapon.try_fire()
		_check("Gatling Surge Rank %d does not trigger on 14 shots" % r,
			p.weapon.aspect_behaviors.surge_shot_counter == 14
			and not near_proj.is_queued_for_deletion()
			and is_equal_approx((near_enemy.health as Health).health, 1000.0))

		p.weapon._cooldown = 0.0
		p.weapon.overheat_heat = 0.0
		p.weapon.try_fire()
		var near_dealt := 1000.0 - (near_enemy.health as Health).health
		var far_dealt := 1000.0 - (far_enemy.health as Health).health
		_check("Gatling Surge Rank %d 15th shot clears 6m bullets and splashes exact %.0f AoE damage" % [r, surge_dmgs[r - 1]],
			near_proj.is_queued_for_deletion()
			and not far_proj.is_queued_for_deletion()
			and absf(near_dealt - surge_dmgs[r - 1]) < 0.1
			and is_equal_approx(far_dealt, 0.0),
			"near_del=%s far_del=%s near_dmg=%.1f far_dmg=%.1f" % [str(near_proj.is_queued_for_deletion()), str(far_proj.is_queued_for_deletion()), near_dealt, far_dealt])
		if is_instance_valid(near_proj):
			near_proj.queue_free()
		if is_instance_valid(far_proj):
			far_proj.queue_free()

	near_enemy.node.queue_free()
	far_enemy.node.queue_free()
	p.queue_free()
	await _frames(2)


func _test_laser_aspects() -> void:
	# Floor for prism tower deployment
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CollisionLayers.WORLD
	floor_body.collision_mask = 0
	var fshape := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(60.0, 1.0, 60.0)
	fshape.shape = fbox
	fshape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(fshape)
	add_child(floor_body)

	# 1. Laser Refractor Tower (Pride — Star Design): C-key deploys 6s tower; beam splits 360° into 3/4/5 homing lasers
	var p := _spawn_combat_rig("laser", "laser_refractor", 1)
	var ring_enemies: Array[Dictionary] = []
	var offsets: Array[Vector3] = [
		Vector3(4.5, 0, -7.5),
		Vector3(-4.5, 0, -7.5),
		Vector3(0.0, 0, -13.0),
		Vector3(5.5, 0, -11.0),
		Vector3(-5.5, 0, -11.0),
		Vector3(0.0, 0, -15.5), # 6th enemy behind tower to confirm cap at 3/4/5 without blocking primary beam
	]
	for pos in offsets:
		ring_enemies.append(_spawn_dummy(pos, 1000.0))
	await _physics_frames(2)

	var expected_splits: Array[int] = [3, 4, 5]
	for r in [1, 2, 3]:
		p.equip_weapon("laser", 1, "laser_refractor", r)
		p.weapon.aspect_behaviors.reset_runtime_state()
		for e in ring_enemies:
			(e.health as Health).health = 1000.0
		_aim_player_at(p, Vector3(0.0, 0.5, -7.5))
		var deployed := p.combat_traits.try_activate_c_slot()
		var tower := p.weapon.aspect_behaviors.active_tower
		await _physics_frames(2)
		_check("Laser Refractor Rank %d C-key deploys 6s Platinum Prism Tower" % r,
			deployed and is_instance_valid(tower) and absf(tower.remaining - 6.0) < 0.25)

		# Aim primary beam directly at the prism tower crystal receptor
		_aim_player_at(p, tower.core_global_position())
		p.weapon.beam_heat = 0.5
		p.weapon._step_beam(0.10)
		var damaged_count := 0
		for e in ring_enemies:
			if (e.health as Health).health < 1000.0:
				damaged_count += 1
		_check("Laser Refractor Rank %d splits 360° into exact %d homing lasers hitting enemies" % [r, expected_splits[r - 1]],
			tower.active_beam_targets.size() == expected_splits[r - 1]
			and damaged_count == expected_splits[r - 1],
			"targets=%d damaged=%d" % [tower.active_beam_targets.size(), damaged_count])

	# Verify tower expires after 6.0s
	var tower_exp := p.weapon.aspect_behaviors.active_tower
	tower_exp._process(6.1)
	await _frames(1)
	_check("Laser Refractor Tower expires cleanly after 6.0s", not is_instance_valid(tower_exp))

	for e in ring_enemies:
		(e.node as Node).queue_free()

	# 2. Laser Slumber (Sloth): full-heat beam stacks 35%/45%/55%/s -> 100% freezes 1.5s + next burst +60% vuln
	var freeze_host := Node3D.new()
	freeze_host.position = Vector3(0, 0, -8.0)
	var f_script := GDScript.new()
	f_script.source_code = "extends Node3D\nvar boon_stunned := false\nvar boon_time_scale := 1.0\nvar boon_movement_scale := 1.0\nvar is_boss := false\n"
	f_script.reload()
	freeze_host.set_script(f_script)
	var fh := Health.new()
	fh.name = "Health"
	fh.team = 1
	fh.max_health = 2000.0
	fh.health = 2000.0
	freeze_host.add_child(fh)
	var fhb := Hitbox.new()
	fhb.position = Vector3(0, 1.2, 0)
	var fcs := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(1.5, 2.2, 1.5)
	fcs.shape = fb
	fhb.add_child(fcs)
	freeze_host.add_child(fhb)
	add_child(freeze_host)
	await _physics_frames(2)

	var rates: Array[float] = [0.35, 0.45, 0.55]
	for r in [1, 2, 3]:
		p.equip_weapon("laser", 1, "laser_slumber", r)
		var old_st := freeze_host.get_node_or_null("CrystalSlumberStatus")
		if old_st != null:
			freeze_host.remove_child(old_st)
			old_st.queue_free()
		freeze_host.boon_stunned = false
		freeze_host.boon_time_scale = 1.0
		fh.health = 2000.0
		_aim_player_at(p, Vector3(0, 1.2, -8.0))

		# Non-full heat does NOT stack crystallization
		p.weapon.beam_heat = 0.5
		p.weapon._aspect(&"beam_tick", {"delta": 1.0, "collider": fhb, "heat": 0.5, "ramp_scale": 1.6, "fx_tick": false})
		_check("Laser Slumber Rank %d does not crystallize below full heat" % r,
			freeze_host.get_node_or_null("CrystalSlumberStatus") == null)

		# Full-heat beam stacks exact 35%/45%/55% per second
		p.weapon.beam_heat = 1.0
		p.weapon._aspect(&"beam_tick", {"delta": 1.0, "collider": fhb, "heat": 1.0, "ramp_scale": 2.2, "fx_tick": false})
		var st := freeze_host.get_node_or_null("CrystalSlumberStatus") as CrystalSlumberStatus
		_check("Laser Slumber Rank %d stacks exact %.0f%% crystallization in 1.0s at full heat" % [r, rates[r - 1] * 100.0],
			st != null and absf(st.progress - rates[r - 1]) < 0.01 and not st.is_frozen(),
			"prog=%.3f" % (st.progress if st != null else -1.0))

		# Push to 100% -> triggers 1.5s freeze + +60% next-burst vulnerability
		var need_sec := (1.0 - st.progress) / rates[r - 1] + 0.05
		p.weapon._aspect(&"beam_tick", {"delta": need_sec, "collider": fhb, "heat": 1.0, "ramp_scale": 2.2, "fx_tick": false})
		_check("Laser Slumber Rank %d freezes enemy for 1.5s and arms +60%% vulnerability at 100%%" % r,
			st.is_frozen()
			and absf(st.frozen_remaining - 1.5) < 0.02
			and bool(freeze_host.boon_stunned)
			and is_equal_approx(float(freeze_host.boon_time_scale), 0.0)
			and st.has_vulnerability())

		# R1 P1#8: Continuous primary beam ticks must NOT consume +60% next-burst vulnerability
		var hp_beam_pre := fh.health
		fh.apply_damage(10.0, Hitbox.BodyPart.BODY, p, {"kind": &"gun", "beam": true})
		var beam_dealt := hp_beam_pre - fh.health
		_check("R1 P1#8: Laser Slumber Rank %d continuous beam tick does not eat +60%% vulnerability" % r,
			absf(beam_dealt - 10.0) < 0.1 and st.has_vulnerability())

		# Next discrete burst hit consumes +60% vulnerability (100 -> 160 damage)
		var hp_pre := fh.health
		fh.apply_damage(100.0, Hitbox.BodyPart.BODY, p, {"kind": &"blade"})
		var burst_dealt := hp_pre - fh.health
		_check("Laser Slumber Rank %d next burst deals exact +60%% (160) and consumes vulnerability" % r,
			absf(burst_dealt - 160.0) < 0.1 and not st.has_vulnerability(),
			"dealt=%.2f" % burst_dealt)

		# Freeze expires after 1.5s via BoonManager status timer
		p.boons._tick_statuses(p.boons._statuses, 1.55, false)
		st._physics_process(0.05)
		_check("Laser Slumber Rank %d unfreezes enemy cleanly after 1.5s" % r,
			not st.is_frozen() and not bool(freeze_host.boon_stunned) and is_equal_approx(float(freeze_host.boon_time_scale), 1.0))

	# R1 P1#9: Boss Hard CC DR enforces 1.5s -> 0.75s on 2nd freeze within 12s
	freeze_host.is_boss = true
	var boss_st := freeze_host.get_node_or_null("CrystalSlumberStatus") as CrystalSlumberStatus
	if boss_st != null:
		freeze_host.remove_child(boss_st)
		boss_st.queue_free()
	p.equip_weapon("laser", 1, "laser_slumber", 3)
	p.weapon.beam_heat = 1.0
	p.weapon._aspect(&"beam_tick", {"delta": 2.0, "collider": fhb, "heat": 1.0, "ramp_scale": 2.2, "fx_tick": false})
	boss_st = freeze_host.get_node_or_null("CrystalSlumberStatus") as CrystalSlumberStatus
	var first_boss_freeze := boss_st.frozen_remaining if boss_st != null else -1.0
	p.boons._tick_statuses(p.boons._statuses, 1.6, false)
	boss_st._physics_process(0.05)
	p.weapon._aspect(&"beam_tick", {"delta": 2.0, "collider": fhb, "heat": 1.0, "ramp_scale": 2.2, "fx_tick": false})
	var second_boss_freeze := boss_st.frozen_remaining if boss_st != null else -1.0
	_check("R1 P1#9: Laser Slumber enforces Boss Hard CC DR (1.5s -> 0.75s on 2nd freeze)",
		absf(first_boss_freeze - 1.5) < 0.05 and absf(second_boss_freeze - 0.75) < 0.05,
		"first=%.3f second=%.3f" % [first_boss_freeze, second_boss_freeze])

	freeze_host.queue_free()
	floor_body.queue_free()
	p.queue_free()
	await _frames(2)


func _test_orthogonality_lv_and_hammers() -> void:
	# Pistol Lv.3 + pistol_duelist Rank 3 + M3 pistol_wild_fan all work together without interference
	var p := _spawn_combat_rig("obsidian_pistol", "pistol_duelist", 3, 3)
	p.set_active_hammers(["pistol_wild_fan"])
	var dummy := _spawn_dummy(Vector3(0, 0, -10), 2000.0)
	await _physics_frames(2)
	_aim_player_at(p, Vector3(0, 1.4, -10))

	p.weapon._aspect(&"reload_finished", {"weapon": p.weapon})
	var hp0 := (dummy.health as Health).health
	p.weapon.try_fan_hammer()
	var dmg := hp0 - (dummy.health as Health).health
	# Pistol Lv.3 damage_mul = 1.16, Duelist Rank 3 = 1.8x, Wild Fan removes 0.85x penalty
	var base_pistol := (load(WeaponCatalog.get_spec("obsidian_pistol").data_path) as WeaponData).damage
	var expected := base_pistol * WeaponCatalog.level_spec("obsidian_pistol", 3).damage_mul * 1.8
	_check("Orthogonality: Pistol Lv.3 + Duelist Rank 3 + M3 Wild Fan stack multiplicatively",
		p.equipped_weapon_level == 3
		and p.equipped_aspect_id == "pistol_duelist"
		and p.has_hammer("pistol_wild_fan")
		and absf(dmg - expected) < 1.0,
		"dmg=%.2f exp=%.2f" % [dmg, expected])

	p.weapon._end_fan_hammer()
	dummy.node.queue_free()
	p.queue_free()

	# R1 P1#2: Metronome preserves stacks on burst_followup and resets on held auto-repeat (manual_tap=false)
	var pr := _spawn_combat_rig("rifle", "rifle_metronome", 3)
	pr.weapon.aspect_behaviors.reset_runtime_state()
	var c1 := {"manual_tap": true, "damage_multiplier": 1.0}
	pr.weapon._aspect(&"fire_before", c1)
	pr.weapon.aspect_behaviors.step_aspect(0.22)
	var c2 := {"manual_tap": true, "damage_multiplier": 1.0}
	pr.weapon._aspect(&"fire_before", c2)
	var c_follow := {"manual_tap": true, "burst_followup": true, "damage_multiplier": 1.0}
	pr.weapon._aspect(&"fire_before", c_follow)
	var stacks_after_followup := pr.weapon.aspect_behaviors.metronome_stacks
	pr.weapon.aspect_behaviors.step_aspect(0.28)
	var c_auto := {"manual_tap": false, "damage_multiplier": 1.0}
	pr.weapon._aspect(&"fire_before", c_auto)
	_check("R1 P1#2: Rifle Metronome keeps stacks across burst_followup and resets on held auto-repeat",
		stacks_after_followup == 2 and pr.weapon.aspect_behaviors.metronome_stacks == 0)
	pr.queue_free()

	# R1 P1#4: Split-Eye locks target via FearPulseMark child even without active PanicFlaw facets
	var ps := _spawn_combat_rig("obsidian_pistol", "pistol_split_eye", 2)
	var fmarked := _spawn_dummy(Vector3(2.8, 0, -10.0), 1000.0)
	var fmark_node := Node3D.new()
	fmark_node.name = "FearPulseMark"
	fmarked.node.add_child(fmark_node)
	await _physics_frames(2)
	_aim_player_at(ps, Vector3(0.0, 1.4, -10.0))
	var fctx := {"origin": ps.weapon.camera.global_position, "direction": -ps.weapon.camera.global_basis.z, "fan_hammer": true}
	ps.weapon._aspect(&"fan_shot_before", fctx)
	_check("R1 P1#4: Pistol Split-Eye locks FearPulseMark target even after flaw facet breaks",
		bool(fctx.get("split_eye_locked", false)))
	fmarked.node.queue_free()
	ps.queue_free()

	# R1 P1#7: Laser Refractor defers tower spawn on deferred_landing PULSE and spawns on pulse_landed
	var pl := _spawn_combat_rig("laser", "laser_refractor", 3)
	pl.weapon.aspect_behaviors.reset_runtime_state()
	pl.boons.pulse_casted.emit(null, {"deferred_landing": true, "origin": Vector3.ZERO, "direction": Vector3.FORWARD})
	var tower_before_land := pl.weapon.aspect_behaviors.active_tower
	pl.boons.notify_pulse_landed(Vector3(0.0, 0.5, -12.0))
	var tower_after_land := pl.weapon.aspect_behaviors.active_tower
	_check("R1 P1#7: Laser Refractor waits for pulse_landed on deferred projectile PULSE and spawns at landing",
		tower_before_land == null
		and is_instance_valid(tower_after_land)
		and absf(tower_after_land.global_position.z - (-12.0)) < 0.25)
	if is_instance_valid(tower_after_land):
		tower_after_land.queue_free()

	# R2 P1#1: Laser H2 Pulse Cannon stacks laser_slumber crystallization even when crystal shield absorbs 100% of damage
	var sh_host := Node3D.new()
	sh_host.position = Vector3(0.0, 0.0, -8.0)
	var sh_script := GDScript.new()
	sh_script.source_code = "extends Node3D\nvar boon_stunned := false\nvar boon_time_scale := 1.0\nvar boon_movement_scale := 1.0\nvar is_boss := false\n"
	sh_script.reload()
	sh_host.set_script(sh_script)
	var sh_h := Health.new()
	sh_h.name = "Health"
	sh_h.team = 1
	sh_h.max_health = 1000.0
	sh_h.health = 1000.0
	sh_h.max_shield = 500.0
	sh_h.shield_points = 500.0
	sh_host.add_child(sh_h)
	var sh_hb := Hitbox.new()
	sh_hb.position = Vector3(0.0, 1.2, 0.0)
	var sh_cs := CollisionShape3D.new()
	var sh_box := BoxShape3D.new()
	sh_box.size = Vector3(1.5, 2.2, 1.5)
	sh_cs.shape = sh_box
	sh_hb.add_child(sh_cs)
	sh_host.add_child(sh_hb)
	add_child(sh_host)
	pl.equip_weapon("laser", 1, "laser_slumber", 3)
	pl.set_active_hammers(["laser_pulse_cannon"])
	await _physics_frames(2)
	_aim_player_at(pl, Vector3(0.0, 1.2, -8.0))
	var eh := pl.weapon.get_energy_hammers()
	pl.weapon.ammo = pl.weapon.magazine_capacity()
	eh.step_pulse_cannon(0.85, true)
	var sh_st := sh_host.get_node_or_null("CrystalSlumberStatus") as CrystalSlumberStatus
	_check("R2 P1#1: Laser H2 Pulse Cannon stacks Slumber crystallization even when crystal shield absorbs 100%",
		sh_st != null and sh_st.progress > 0.5 and is_equal_approx(sh_h.health, 1000.0) and sh_h.shield_points < 500.0,
		"st=%s prog=%.2f hp=%.1f sh=%.1f" % [str(sh_st != null), sh_st.progress if sh_st != null else -1.0, sh_h.health, sh_h.shield_points])
	sh_host.queue_free()

	# R2 P1#7: Sloth PULSE orb passing through PrismRefractorTower receptor in same step still hits wall behind it
	var back_wall := StaticBody3D.new()
	back_wall.collision_layer = CollisionLayers.WORLD
	back_wall.collision_mask = 0
	back_wall.position = Vector3(0.0, 1.2, -5.0)
	var bws := CollisionShape3D.new()
	var bwb := BoxShape3D.new()
	bwb.size = Vector3(6.0, 4.0, 0.4)
	bws.shape = bwb
	back_wall.add_child(bws)
	add_child(back_wall)
	var prism_in_front := WeaponAspectVFX.PrismRefractorTower.new()
	add_child(prism_in_front)
	prism_in_front.global_position = Vector3(0.0, 0.0, -4.3)
	await _physics_frames(2)
	var sloth_fx := SlothEffect.new()
	sloth_fx.setup(pl.boons)
	var landed_pos := [Vector3.ZERO]
	var land_cb := func(pos: Vector3): landed_pos[0] = pos
	pl.boons.pulse_landed.connect(land_cb)
	sloth_fx._pulse_orbs.append({
		"position": Vector3(0.0, 1.2, -3.5),
		"direction": Vector3(0.0, 0.0, -1.0),
		"speed": 180.0,
		"traveled": 0.0,
		"max_distance": 16.0,
		"node": null,
	})
	sloth_fx._tick_pulse_orbs(0.016)
	pl.boons.pulse_landed.disconnect(land_cb)
	_check("R2 P1#7: Sloth PULSE orb skips PrismReceptor and still hits back wall on same tick",
		sloth_fx._pulse_orbs.is_empty() and absf(landed_pos[0].z - (-4.8)) < 0.35,
		"landed=%s orbs=%d" % [str(landed_pos[0]), sloth_fx._pulse_orbs.size()])
	sloth_fx.cleanup()
	prism_in_front.queue_free()
	back_wall.queue_free()

	pl.queue_free()
	await _frames(2)


func _test_hub_armory_aspects_ui_and_materials() -> void:
	var hub := HUB_SCENE.instantiate() as StasisHub
	add_child(hub)
	await _physics_frames(3)

	var gallery := hub.armory_gallery
	_check("ArmoryGallery showcases all 5 weapons before pickup",
		gallery != null
		and gallery.slot_count() == 5
		and gallery.is_slot_showing_weapon("obsidian_pistol")
		and gallery.is_slot_showing_weapon("laser"))

	MetaProgression.settle_run("m5-2-hub-ui", 400, 40)
	var armory := load("res://ui/weapon_armory/weapon_armory.tscn").instantiate() as WeaponArmory
	hub.add_child(armory)
	armory.setup(MetaProgression, hub.player)
	await _frames(2)

	# Unlock & equip Laser -> select Laser -> unlock Refractor Tower -> upgrade to Rank 2 -> equip
	(armory._cards["laser"].unlock_button as Button).pressed.emit()
	(armory._cards["laser"].equip_button as Button).pressed.emit()
	armory.select_weapon("laser")
	await _frames(1)

	_check("WeaponArmory displays 3 aspect cards for selected weapon",
		armory._aspect_cards.size() == 3
		and armory._aspect_cards.has("laser_original")
		and armory._aspect_cards.has("laser_refractor")
		and armory._aspect_cards.has("laser_slumber"))

	var ref_card: Dictionary = armory._aspect_cards["laser_refractor"]
	(ref_card["unlock_button"] as Button).pressed.emit()
	(ref_card["upgrade_button"] as Button).pressed.emit()
	(ref_card["equip_button"] as Button).pressed.emit()
	await _frames(2)

	_check("Armory UI unlock+upgrade+equip syncs MetaProgression, raises held weapon with aspect materials, and switches laser plinth to held sigil",
		MetaProgression.is_aspect_unlocked("laser_refractor")
		and MetaProgression.get_aspect_rank("laser_refractor") == 2
		and MetaProgression.get_equipped_aspect("laser") == "laser_refractor"
		and hub.player.equipped_aspect_id == "laser_refractor"
		and hub.player.equipped_aspect_rank == 2
		and hub.player.is_weapon_held()
		and hub.player.weapon.visible
		and str(hub.player.weapon._view.get_meta(&"applied_aspect_id", "")) == "laser_refractor"
		and gallery != null
		and not gallery.is_slot_showing_weapon("laser")
		and gallery.is_slot_showing_held_sigil("laser")
		and gallery.is_slot_showing_weapon("obsidian_pistol"))

	armory.close()
	hub.queue_free()
	await _frames(2)
