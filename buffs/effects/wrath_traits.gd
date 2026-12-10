class_name WrathTraits
extends RefCounted
const SHRAPNEL := "wrath_shrapnel"
const RETALIATION := "wrath_retaliation"
const DESPERATION := "wrath_desperation"
const RELOAD := "wrath_reload"
const CRUSHER := "wrath_crusher"
const CHAIN := "wrath_chain"
const BREAKER := "wrath_breaker"
const FRENZY := "wrath_frenzy"
const LEGENDARY := "wrath_cataclysm"
var _host: WeakRef
var host: WrathBoons:
	get:
		return _host.get_ref() as WrathBoons
var manager: BoonManager
var empowered_magazine := false
var frenzy_stacks := 0
var frenzy_left := 0.0
var _rupturing := false
var _desperation_multiplier := -1.0
var _owned_nodes: Array[Node] = []

func _init(owner_effect: WrathBoons) -> void:
	_host = weakref(owner_effect)
	manager = owner_effect.manager

func on_event(event: StringName, ctx: Dictionary) -> void:
	match event:
		&"shoot_before":
			if empowered_magazine and manager.has(RELOAD):
				ctx.damage_multiplier *= host._parameter(RELOAD, "damage_multiplier", 2.0)
		&"reload_started":
			empowered_magazine = false
		&"damage_after":
			if manager.health.is_dead() or float(ctx.get("resolved_damage", 0.0)) <= 0.0:
				return
			if manager.has(RELOAD) and manager.weapon.is_reloading() and manager.weapon._reload_empty:
				empowered_magazine = manager.weapon.complete_reload()
			if manager.has(RETALIATION) and manager.is_enemy(ctx.get("source")):
				manager.set_modifier(&"wrath_retaliation", {Stats.DAMAGE: {"mul": host._parameter(RETALIATION, "damage_multiplier", 1.4)}}, 3.0)
				for enemy in manager.targets_in_radius(manager.player.global_position + Vector3.UP, host._parameter(RETALIATION, "radius", 4.0)):
					host.knock(enemy, enemy.global_position - manager.player.global_position, 3.0,
						{"kind": &"retaliation", "proc_depth": 0})
				manager.feedback(manager.player.global_position + Vector3.UP, WrathBoons.COLOR, 1.1)
		&"enemy_killed":
			if manager.has(FRENZY) and ctx.get("source") == manager.player:
				frenzy_stacks = mini(5, frenzy_stacks + 1)
				frenzy_left = 4.0
				_refresh_frenzy()
		&"boon_upgraded":
			if frenzy_stacks > 0 and manager.has(FRENZY):
				_refresh_frenzy()
			if manager.has(RETALIATION):
				var ret_rem := manager.modifier_remaining(&"wrath_retaliation")
				if ret_rem > 0.0:
					manager.set_modifier(&"wrath_retaliation", {Stats.DAMAGE: {"mul": host._parameter(RETALIATION, "damage_multiplier", 1.4)}}, ret_rem)
	_refresh_desperation()

func tick(delta: float) -> void:
	_refresh_desperation()
	if frenzy_left > 0.0:
		frenzy_left -= delta
	if not manager.has(FRENZY) or frenzy_left <= 0.0:
		frenzy_stacks = 0
		manager.remove_modifier(&"wrath_frenzy")
	if not manager.has(RETALIATION):
		manager.remove_modifier(&"wrath_retaliation")
	if not manager.has(RELOAD):
		empowered_magazine = false
	for node in _owned_nodes:
		if is_instance_valid(node) and node is WrathEmbers and not manager.has(CRUSHER):
			node.queue_free()
	_owned_nodes = _owned_nodes.filter(func(node): return is_instance_valid(node))

func _refresh_desperation() -> void:
	if not manager.has(DESPERATION) or manager.health.is_dead():
		manager.remove_modifier(&"wrath_desperation")
		_desperation_multiplier = -1.0
		return
	var ratio := manager.health.health / manager.health.max_health
	var bonus := host._parameter(DESPERATION, "max_bonus", 0.6) * clampf((1.0 - ratio) / 0.7, 0.0, 1.0)
	if not is_equal_approx(_desperation_multiplier, 1.0 + bonus):
		_desperation_multiplier = 1.0 + bonus
		manager.set_modifier(&"wrath_desperation", {Stats.DAMAGE: {"mul": _desperation_multiplier}})

func _refresh_frenzy() -> void:
	var boost := 1.0 + frenzy_stacks * host._parameter(FRENZY, "stack_bonus", 0.1)
	manager.set_modifier(&"wrath_frenzy", {Stats.MOVE_SPEED: {"mul": boost}, Stats.MELEE_SPEED: {"mul": boost}, Stats.ARMOR: {"add": 1.0}})

func damage_multiplier() -> float:
	return host._parameter(CRUSHER, "slam_multiplier", 1.8) if manager.has(CRUSHER) else 1.0

func elite_force_scale() -> float:
	return 0.85 if manager.has(BREAKER) else 0.45

func full_pair_damage(ctx: Dictionary, target: Node) -> bool:
	return manager.has(CHAIN) and ctx.get("collider") == target and manager.is_enemy(target)

func before_slam(ctx: Dictionary) -> void:
	if not manager.has(BREAKER):
		return
	var health := manager.health_of(ctx.target)
	if health != null and health.break_shield() > 0.0:
		manager.apply_damage(ctx.target, float(ctx.damage) * host._parameter(BREAKER, "shield_break_multiplier", 2.5), {"tag": &"wrath_shield_break", "proc_depth": ctx.proc_depth,
			"true_damage": true})
		ctx.shield_broken = true

func after_slam(ctx: Dictionary) -> void:
	var point: Vector3 = ctx.position
	var normal: Vector3 = ctx.normal
	var depth := int(ctx.proc_depth) + 1
	if manager.has(SHRAPNEL):
		var forward := Vector3(normal.x, 0.0, normal.z).normalized()
		if forward.length_squared() < 0.01:
			forward = Vector3.FORWARD
		for index in 5:
			var direction := forward.rotated(Vector3.UP, deg_to_rad(-80.0 + index * 40.0))
			_owned_nodes.append(WrathSpike.launch(manager, point + normal * 0.15, direction, depth))
	if manager.has(CRUSHER):
		_owned_nodes.append(WrathEmbers.create(manager, point, normal, depth))
	if manager.has(LEGENDARY):
		_ground_spike(ctx.target.global_position)
		if not _rupturing:
			_rupturing = true
			for status in host._spite.values():
				if is_instance_valid(status):
					status.rupture_if_moving()
			_rupturing = false

func _ground_spike(point: Vector3) -> void:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var seed_val := fmod(absf(point.x * 3.7 + point.z * 6.1), 20.0)
	var spire_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_CRYSTAL_PROJ, {
		"time_offset": seed_val,
		"obsidian_color": Color(0.025, 0.008, 0.008, 1.0),
		"vein_color": Color(1.0, 0.24, 0.05, 1.0),
		"rim_color": Color(1.0, 0.82, 0.38, 1.0),
		"vein_scale": 4.2,
		"vein_width": 0.30,
		"emission_strength": 2.4 if not is_prism else 2.9,
		"roughness_val": 0.20,
	})
	# Root MUST be a MeshInstance3D to satisfy wrath_traits_test ground-crystal visibility check.
	var main_spire := MeshInstance3D.new()
	main_spire.name = "WrathCataclysmSpire"
	main_spire.mesh = BoonVfxStyle.faceted_crystal_mesh(0.38, 2.0, 6, true, 0.28)
	main_spire.material_override = spire_mat
	main_spire.rotation = Vector3(0.08, 0.35, -0.06)
	main_spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 3:
		var ang := float(i) * TAU / 3.0 + 0.5
		var sub := MeshInstance3D.new()
		sub.mesh = BoonVfxStyle.faceted_crystal_mesh(0.18, 1.15, 5, true, 0.30)
		sub.material_override = spire_mat
		sub.position = Vector3(cos(ang) * 0.38, -0.43, sin(ang) * 0.38)
		sub.rotation = Vector3(sin(ang) * 0.38, ang, -cos(ang) * 0.38)
		sub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		main_spire.add_child(sub)
	manager.player.get_parent().add_child(main_spire)
	main_spire.global_position = point + Vector3.UP * 0.85
	main_spire.scale = Vector3(1.0, 0.05, 1.0)
	var tween := main_spire.create_tween()
	tween.tween_property(main_spire, "scale:y", 1.0, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.26)
	tween.tween_method(func(v: float) -> void:
		if is_instance_valid(spire_mat):
			spire_mat.set_shader_parameter("dissolve", v), 0.0, 1.0, 0.28)
	tween.tween_callback(main_spire.queue_free)
	_owned_nodes.append(main_spire)
	BoonVfxParticles.spawn_burst(
		manager.player.get_parent(), point + Vector3.UP * 0.25,
		12 if not is_prism else 18, 0.55,
		1.2, 3.2, 2.5, 5.4, 9.2, 0.052,
		Color(1.0, 0.82, 0.36, 0.92), WrathBoons.COLOR, 2.4 if not is_prism else 3.0,
		seed_val, 0.30, 0.0, 2.0)

func cleanup() -> void:
	for source in [&"wrath_retaliation", &"wrath_desperation", &"wrath_frenzy"]:
		manager.remove_modifier(source)
	for node in _owned_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_owned_nodes.clear()
