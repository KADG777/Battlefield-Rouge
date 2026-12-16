extends Node
## Regression & contract suite for:
## 1. Zero blue/cyan VFX leaks across Sloth enemies, SlothColossus, GravityPulseFx,
##    GroundRippleFx defaults, and Sloth miniboss/elite crowns.
## 2. SorrowCry (wave_mode == 1) & Sorrow miniboss crown zero-regression.
## 3. SlothEnemy(Kind.ANCHOR) amber Bastion tether beams & cleanup.
## 4. SlothEnemy(Kind.ANCHOR) reworked contracting amber bell seal (single heavy
##    detonation with clear cast conduit + prism, zero multi-tick puddle DOT).

const SLOTH_ENEMY_SCENE := preload("res://actors/enemy/sloth/sloth_enemy.tscn")
const SLOTH_MIRE_SCENE := preload("res://actors/enemy/sloth/sloth_mire.tscn")
const SLOTH_MAGE_SCENE := preload("res://actors/enemy/sloth/sloth_charge_mage.tscn")
const SLOTH_REALM_ENEMY_SCENE := preload("res://actors/enemy/sloth/sloth_realm_enemy.tscn")
const SLOTH_COLOSSUS_SCENE := preload("res://actors/boss/sloth_colossus/sloth_colossus.tscn")
const SORROW_ENEMY_SCENE := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn")
const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const SHOCKWAVE_SHADER := preload("res://assets/shaders/vfx_enemy_shockwave.gdshader")

var _checks := 0
var _failures := 0
var _finished := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _run()
	var ok := _finished and _failures == 0
	print("SLOTH AMBER VFX & ANCHOR: %s (%d checks, %d failed%s)" % [
		"ALL PASSED" if ok else "FAIL", _checks, _failures,
		"" if _finished else ", run did not finish"])
	get_tree().quit(0 if ok else 1)


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("  FAIL: %s" % label)
	else:
		print("  PASS: %s" % label)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _make_floor() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 0.4, 60.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.2, 0.0)
	body.add_child(shape)
	add_child(body)
	return body


func _make_player(pos: Vector3) -> Player:
	var p := PLAYER_SCENE.instantiate() as Player
	p.position = pos
	add_child(p)
	p.set_physics_process(false)
	return p


func _is_blue_dominant(c: Color) -> bool:
	var peak := maxf(c.r, maxf(c.g, c.b))
	if peak <= 0.08:
		return false
	return c.b > c.r + 0.05


func _collect_blue_violations(root: Node, prefix := "") -> Array[String]:
	var violations: Array[String] = []
	if not is_instance_valid(root):
		return violations
	var tag: String = "%s/%s" % [prefix, str(root.name)] if not prefix.is_empty() else str(root.name)
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		var mats: Array[Material] = []
		if mi.material_override != null:
			mats.append(mi.material_override)
		elif mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var sm: Material = mi.get_active_material(s)
				if sm != null:
					mats.append(sm)
		for mat in mats:
			if mat is StandardMaterial3D:
				var std := mat as StandardMaterial3D
				if _is_blue_dominant(std.albedo_color):
					violations.append("%s.albedo=%s" % [tag, str(std.albedo_color)])
				if std.emission_enabled and _is_blue_dominant(std.emission):
					violations.append("%s.emission=%s" % [tag, str(std.emission)])
			elif mat is ShaderMaterial:
				var shm := mat as ShaderMaterial
				if shm.shader == SHOCKWAVE_SHADER:
					var wm: Variant = shm.get_shader_parameter("wave_mode")
					if wm != null and int(wm) == 1:
						violations.append("%s.wave_mode=1(sorrow_blue)" % tag)
				for param in [
					"primary_color", "core_color", "dark_color", "amber_gold",
					"amber_deep", "glint_color", "accent_color", "rim_highlight",
					"base_color", "emission_color", "rim_color", "cloth_color",
					"spec_color",
				]:
					var val: Variant = shm.get_shader_parameter(param)
					if val is Color and _is_blue_dominant(val as Color):
						violations.append("%s.%s=%s" % [tag, param, str(val)])
	elif root is OmniLight3D:
		var ol := root as OmniLight3D
		if _is_blue_dominant(ol.light_color):
			violations.append("%s.light_color=%s" % [tag, str(ol.light_color)])
	for child in root.get_children():
		violations.append_array(_collect_blue_violations(child, tag))
	return violations


func _clear_nodes(nodes: Array) -> void:
	for n in nodes:
		if is_instance_valid(n):
			n.queue_free()
	await _frames(3)


func _run() -> void:
	await _suite_gravity_pulse_and_defaults()
	await _suite_sloth_units_and_colossus_palette()
	await _suite_miniboss_crown_and_sorrow_regression()
	await _suite_anchor_tethers_and_bell_rework()
	_finished = true


func _suite_gravity_pulse_and_defaults() -> void:
	print("== 1. GravityPulseFx & GroundRippleFx amber palette")
	var stage := Node3D.new()
	add_child(stage)
	var pulse := RealmCounterVfx.spawn_gravity_pulse(stage, Vector3.ZERO, 3.2)
	await _frames(2)
	var shock_node := pulse.get_node_or_null("AmberBellShockwave") as MeshInstance3D
	var shock_mat := shock_node.material_override as ShaderMaterial if shock_node != null else null
	var wm := int(shock_mat.get_shader_parameter("wave_mode")) if shock_mat != null else -1
	_check("GravityPulseFx uses dedicated Sloth amber wave_mode == 5 (got %d)" % wm, wm == 5)
	_check("GravityPulseFx includes 3D AmberBellCrest halo", pulse.get_node_or_null("AmberBellCrest") != null)
	var pulse_violations := _collect_blue_violations(pulse)
	_check("GravityPulseFx has zero blue/cyan material violations (%s)" % str(pulse_violations),
		pulse_violations.is_empty())

	var burst := RealmCounterVfx.spawn_counter_burst(stage, Vector3(3.0, 0.0, 0.0), &"sloth_vs_wrath", "AMBER")
	await _frames(2)
	var burst_violations := _collect_blue_violations(burst)
	_check("sloth_vs_wrath CounterBurstFx has zero blue/cyan violations (%s)" % str(burst_violations),
		burst_violations.is_empty())

	var ripple := EnemyVfxStyle.GroundRippleFx.new()
	_check("GroundRippleFx default primary/core colors are warm amber (R > B)",
		not _is_blue_dominant(ripple.primary_color) and not _is_blue_dominant(ripple.core_color)
		and ripple.primary_color.r > ripple.primary_color.b)
	ripple.free()
	await _clear_nodes([stage])


func _suite_sloth_units_and_colossus_palette() -> void:
	print("== 2. All Sloth enemies & SlothColossus zero blue-leak audit")
	var floor_body := _make_floor()
	var player := _make_player(Vector3(0.0, 0.0, 6.0))
	var spawned: Array = [floor_body, player]
	var violations: Array[String] = []

	for realm_flag in [true, false]:
		for k in [SlothEnemy.Kind.LINGERER, SlothEnemy.Kind.ANCHOR, SlothEnemy.Kind.RECLUSE]:
			var e := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
			e.kind = k
			e.realm_encounter = realm_flag
			e.opening_delay = 0.0
			e.position = Vector3(float(k) * 4.0, 0.0, 0.0)
			add_child(e)
			spawned.append(e)
			e.setup(player, [])
			e.cast_attack()
			await _frames(2)
			if realm_flag:
				violations.append_array(_collect_blue_violations(e))
			elif is_instance_valid(e.active_attack):
				violations.append_array(_collect_blue_violations(e.active_attack))
			e._cancel_attack()
			e.set_physics_process(false)

	var mire := SLOTH_MIRE_SCENE.instantiate() as SlothMire
	mire.position = Vector3(-4.0, 0.0, 0.0)
	add_child(mire)
	spawned.append(mire)
	var pool := SlothResinPool.new()
	pool.position = Vector3(-4.0, 0.02, 2.0)
	add_child(pool)
	spawned.append(pool)

	var mage := SLOTH_MAGE_SCENE.instantiate() as SlothChargeMage
	mage.position = Vector3(-8.0, 0.0, 0.0)
	add_child(mage)
	spawned.append(mage)

	for v in [SlothRealmEnemy.Variant.LAGGARD, SlothRealmEnemy.Variant.ANCHOR, SlothRealmEnemy.Variant.RETREATER]:
		var re := SLOTH_REALM_ENEMY_SCENE.instantiate() as SlothRealmEnemy
		re.variant = v
		re.position = Vector3(float(v) * 3.0, 0.0, -5.0)
		add_child(re)
		spawned.append(re)

	var boss := SLOTH_COLOSSUS_SCENE.instantiate() as SlothColossus
	boss.position = Vector3(0.0, 0.0, -12.0)
	add_child(boss)
	spawned.append(boss)
	await _frames(2)
	for unit in [mire, pool, mage, boss]:
		violations.append_array(_collect_blue_violations(unit))
	for child in spawned:
		if child is SlothRealmEnemy:
			violations.append_array(_collect_blue_violations(child))

	# Also inspect SlothColossus attack/well/pylon/collapse shockwave nodes directly
	var well := SlothGravityWell.new()
	well.position = Vector3(5.0, 0.0, -12.0)
	add_child(well)
	spawned.append(well)
	var pylon := SlothShieldPylon.new()
	pylon.position = Vector3(-5.0, 0.0, -12.0)
	add_child(pylon)
	spawned.append(pylon)
	var collapse := SlothLethargyCollapse.new()
	collapse.position = Vector3(0.0, 0.0, -15.0)
	add_child(collapse)
	spawned.append(collapse)
	await _frames(2)
	for fx_node in [well, pylon, collapse]:
		violations.append_array(_collect_blue_violations(fx_node))

	_check("All Sloth enemies & SlothColossus VFX have zero blue/cyan leaks (%s)" % str(violations),
		violations.is_empty())
	await _clear_nodes(spawned)


func _suite_miniboss_crown_and_sorrow_regression() -> void:
	print("== 3. Miniboss crown realm palette & SorrowCry zero-regression")
	var sloth_mb := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	sloth_mb.kind = SlothEnemy.Kind.ANCHOR
	sloth_mb.realm_encounter = true
	sloth_mb.position = Vector3(0.0, 0.0, 0.0)
	sloth_mb.is_miniboss_elite = true
	add_child(sloth_mb)
	sloth_mb.apply_elite(0.65, 1.25, 1.10, &"regen_shield")
	await _frames(2)
	var sloth_halo := sloth_mb.get_node_or_null("EliteHalo")
	_check("Sloth miniboss builds EliteHalo and MinibossInnerCrown",
		sloth_halo != null and sloth_halo.get_node_or_null("MinibossInnerCrown") != null)
	var mb_violations := _collect_blue_violations(sloth_halo)
	_check("Sloth miniboss crown, aura, and regen affix ring have zero blue/cyan (%s)" % str(mb_violations),
		mb_violations.is_empty())

	var sorrow_mb := SORROW_ENEMY_SCENE.instantiate() as Enemy
	sorrow_mb.enemy_realm = &"sorrow"
	sorrow_mb.position = Vector3(6.0, 0.0, 0.0)
	sorrow_mb.is_miniboss_elite = true
	add_child(sorrow_mb)
	sorrow_mb.apply_elite()
	await _frames(2)
	var sorrow_crown := sorrow_mb.get_node_or_null("EliteHalo/MinibossInnerCrown") as MeshInstance3D
	var sorrow_mat := sorrow_crown.material_override as ShaderMaterial if sorrow_crown != null else null
	var sorrow_col: Variant = sorrow_mat.get_shader_parameter("primary_color") if sorrow_mat != null else null
	_check("Sorrow miniboss MinibossInnerCrown stays sapphire blue (B > R)",
		sorrow_col is Color and (sorrow_col as Color).b > (sorrow_col as Color).r + 0.3)

	var cry := SorrowCry.new()
	cry.source = sorrow_mb
	cry.position = Vector3(12.0, 0.0, 0.0)
	add_child(cry)
	var cry_wm := int(cry._wave_mat.get_shader_parameter("wave_mode")) if is_instance_valid(cry) and cry._wave_mat != null else -1
	_check("SorrowCry wave material preserves wave_mode == 1 (got %d)" % cry_wm, cry_wm == 1)

	await _clear_nodes([sloth_mb, sorrow_mb, cry])


func _suite_anchor_tethers_and_bell_rework() -> void:
	print("== 4. ANCHOR Bastion tethers & contracting amber bell seal rework")
	var floor_body := _make_floor()
	var player := _make_player(Vector3(0.0, 0.0, 5.0))
	await _frames(2)

	var anchor := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	anchor.kind = SlothEnemy.Kind.ANCHOR
	anchor.realm_encounter = true
	anchor.opening_delay = 10.0
	anchor.position = Vector3(0.0, 0.0, 0.0)
	add_child(anchor)

	var ally_a := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	ally_a.kind = SlothEnemy.Kind.LINGERER
	ally_a.realm_encounter = true
	ally_a.opening_delay = 10.0
	ally_a.position = Vector3(4.5, 0.0, 0.0)
	add_child(ally_a)

	var ally_b := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	ally_b.kind = SlothEnemy.Kind.RECLUSE
	ally_b.realm_encounter = true
	ally_b.opening_delay = 10.0
	ally_b.position = Vector3(-5.0, 0.0, 1.5)
	add_child(ally_b)

	var ally_far := SLOTH_ENEMY_SCENE.instantiate() as SlothEnemy
	ally_far.kind = SlothEnemy.Kind.LINGERER
	ally_far.realm_encounter = true
	ally_far.opening_delay = 10.0
	ally_far.position = Vector3(16.0, 0.0, 0.0)
	add_child(ally_far)

	anchor.setup(player, [])
	ally_a.setup(player, [])
	ally_b.setup(player, [])
	ally_far.setup(player, [])
	await _frames(6)

	_check("ANCHOR links exactly 2 amber bastion tethers to allies within 8.5m (got %d)" % anchor.bastion_tether_count(),
		anchor.bastion_tether_count() == 2
		and is_equal_approx(ally_a.bastion_armor_reduction, 0.30)
		and is_equal_approx(ally_b.bastion_armor_reduction, 0.30)
		and is_equal_approx(ally_far.bastion_armor_reduction, 0.0))

	var tether_violations: Array[String] = []
	for t in anchor.get_bastion_tethers():
		tether_violations.append_array(_collect_blue_violations(t))
	_check("ANCHOR bastion tethers are 100% warm amber with zero blue leaks", tether_violations.is_empty())

	ally_b.position = Vector3(-15.0, 0.0, 0.0)
	await _frames(4)
	_check("Moving an ally beyond 8.5m detaches its tether and clears bastion armor",
		anchor.bastion_tether_count() == 1 and is_equal_approx(ally_b.bastion_armor_reduction, 0.0))

	# P1 regression: stripped ally severs tether while bastion_stripped_left > 0 and relinks after
	ally_a.strip_bastion_armor(player)
	await _frames(3)
	_check("Stripping ally bastion severs its amber tether and hides hub ring",
		anchor.bastion_tether_count() == 0
		and is_equal_approx(ally_a.bastion_armor_reduction, 0.0)
		and (not is_instance_valid(anchor._bastion_hub_ring) or not anchor._bastion_hub_ring.visible))
	ally_a.bastion_stripped_left = 0.0
	await _frames(3)
	_check("Amber tether reconnects once bastion strip expires",
		anchor.bastion_tether_count() == 1 and is_equal_approx(ally_a.bastion_armor_reduction, 0.30))

	# P1 regression: knockback slide keeps top_level tether anchored to moving ANCHOR
	var anchor_pos_before := anchor.global_position
	var tether_before := anchor.get_bastion_tethers()[0].global_position
	anchor.apply_impact(Vector3.BACK, 10.0, 0.35)
	await _frames(8)
	var expected_mid := ((anchor.global_position + Vector3.UP * 1.38) + (ally_a.global_position + Vector3.UP * 1.12)) * 0.5
	var tether_after := anchor.get_bastion_tethers()[0].global_position
	_check("Knockback slide keeps top_level tether synced to moving ANCHOR",
		anchor.global_position.distance_to(anchor_pos_before) > 0.2
		and tether_after.distance_to(tether_before) > 0.1
		and tether_after.distance_to(expected_mid) < 0.12)

	# P1 regression: stunned/frozen ANCHOR still detaches out-of-range/dead allies and freezes pulse phase
	anchor.boon_stunned = true
	var frozen_phase := anchor._bastion_pulse_time
	ally_b.position = Vector3(-4.0, 0.0, 0.0)
	await _frames(3)
	_check("Stunned ANCHOR freezes tether pulse phase while syncing endpoints",
		is_equal_approx(anchor._bastion_pulse_time, frozen_phase) and anchor.bastion_tether_count() == 2)
	ally_b.position = Vector3(-16.0, 0.0, 0.0)
	await _frames(3)
	_check("Stunned ANCHOR still detaches ally that moves beyond 8.5m",
		anchor.bastion_tether_count() == 1 and is_equal_approx(ally_b.bastion_armor_reduction, 0.0))
	anchor.boon_stunned = false
	anchor._impact_left = 0.0
	var saved_target := anchor.target
	anchor.target = null
	await _frames(3)
	_check("Invalid/dead target branch immediately clears ANCHOR bastion tethers",
		anchor.bastion_tether_count() == 0 and is_equal_approx(ally_a.bastion_armor_reduction, 0.0))
	anchor.target = saved_target
	await _frames(3)
	_check("Restoring valid target re-establishes ANCHOR bastion tether",
		anchor.bastion_tether_count() == 1 and is_equal_approx(ally_a.bastion_armor_reduction, 0.30))

	# Reworked active skill: causal cast beam + descending prism + SINGLE bell detonation
	anchor.set_physics_process(false)
	ally_a.set_physics_process(false)
	ally_b.set_physics_process(false)
	ally_far.set_physics_process(false)
	player.position = Vector3(0.0, 0.0, 5.0)
	_check("ANCHOR casts reworked amber bell seal", anchor.cast_attack())
	var atk := anchor.active_attack
	_check("ANCHOR cast builds visible AnchorCastBeam and AnchorBellPrism",
		is_instance_valid(atk)
		and is_instance_valid(atk._cast_rig)
		and atk._cast_rig.get_node_or_null("AnchorCastBeam") != null
		and atk._cast_rig.get_node_or_null("AnchorBellPrism") != null)

	var seen_pulse_fx := [false]
	var pulse_fx_mode := [-1]
	var on_child := func(node: Node) -> void:
		if node is RealmCounterVfx.GravityPulseFx:
			seen_pulse_fx[0] = true
			node.ready.connect(func() -> void:
				var shock := node.get_node_or_null("AmberBellShockwave") as MeshInstance3D
				if shock != null and shock.material_override is ShaderMaterial:
					pulse_fx_mode[0] = int((shock.material_override as ShaderMaterial).get_shader_parameter("wave_mode"))
			, CONNECT_ONE_SHOT)
	child_entered_tree.connect(on_child)

	var hp_before := player.health.health
	var tagged := [false]
	var tag_cb := func(ctx: Dictionary) -> void:
		if ctx.get("tag", &"") == &"sloth_gravity_pulse":
			tagged[0] = true
	player.health.before_damage.connect(tag_cb)

	var max_pulses := 0
	for _i in 220:
		if is_instance_valid(atk):
			max_pulses = maxi(max_pulses, atk.pulse_count)
		await get_tree().physics_frame
		if not is_instance_valid(atk):
			break
	player.health.before_damage.disconnect(tag_cb)
	child_entered_tree.disconnect(on_child)

	var dmg_taken := hp_before - player.health.health
	_check("ANCHOR bell seal triggers EXACTLY ONE bell detonation (pulses=%d, dmg=%.1f, wave_mode=%d)" % [
		max_pulses, dmg_taken, pulse_fx_mode[0]],
		max_pulses == 1 and bool(tagged[0]) and is_equal_approx(dmg_taken, SlothAttack.ANCHOR_PULSE_DAMAGE)
		and bool(seen_pulse_fx[0]) and pulse_fx_mode[0] == 5)

	# Fair dodge check: walk out before bell strike -> 0 damage & speed restored
	player.position = Vector3(0.0, 0.0, 5.0)
	anchor.cooldown_left = 0.0
	_check("ANCHOR casts second bell seal for dodge verification", anchor.cast_attack())
	var atk2 := anchor.active_attack
	var hp_dodge := player.health.health
	await _frames(45)
	player.position = Vector3(8.0, 0.0, 5.0)
	await _frames(140)
	_check("Walking out before the contracting bell strike deals 0 damage and clears stasis",
		is_equal_approx(player.health.health, hp_dodge) and is_equal_approx(player.stasis_multiplier(), 1.0))
	if is_instance_valid(atk2):
		atk2.cancel()

	# Killing ANCHOR clears all remaining tethers & bastion immediately
	anchor.set_physics_process(true)
	anchor.health.apply_damage(9999.0, Hitbox.BodyPart.BODY, player)
	await _frames(2)
	_check("Killing ANCHOR immediately clears all bastion tethers and ally armor",
		anchor.bastion_tether_count() == 0 and is_equal_approx(ally_a.bastion_armor_reduction, 0.0))

	await _clear_nodes([anchor, ally_a, ally_b, ally_far, player, floor_body])
