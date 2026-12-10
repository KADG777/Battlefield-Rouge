class_name SorrowSplash
extends RefCounted
## 悲伤的核心表现：命中一个敌人，就从它身上向外溅开一圈水波，
## 环里的其他敌人一起吃伤害。
##
## 设计意图：悲伤不是"你打得更疼"，而是"你的伤害会渗到旁边去"。
## 所以它不看层数、不看血量，只要命中就炸——集火一只脆皮也能感受到扩散。

const MAX_TARGETS := 8
## 同一目标被连续命中时不要每次都炸，否则贴脸连发会糊成一片。
const COOLDOWN := 0.18
## 视觉半径比伤害半径小一圈：环只是方向提示，不代表伤害边界。
const RING_SCALE := 0.72

static var _last_fire := {}
## 本帧的仿真时钟，由 SorrowEffect.tick 推进。
## 冷却不能读墙钟：暂停或慢放时墙钟照走，会让"0.18 秒"在实战里变成不可控的值。
static var _clock := 0.0


## 每帧由 SorrowEffect.tick 调用，推进冷却用的仿真时间。
## 没有源敌人时（冲刺落地）用落点位置代表这条冷却键。
static func _origin_key(point: Vector3) -> int:
	return int(point.x * 10.0) * 73856093 ^ int(point.z * 10.0) * 19349663


static func advance_clock(delta: float) -> void:
	_clock += delta


## 返回这次水波打到的敌人（空数组 = 没触发或范围内没人）。
##
## chain_radius > 0 时开启连锁：每个被命中的敌人会以自己为中心再炸一次
## （半径 chain_radius、伤害按 chain_ratio 衰减），最多 chain_depth 层。
static func burst(manager: BoonManager, ctx: Dictionary, radius: float, ratio: float,
		tag: StringName, chain_radius := 0.0, chain_depth := 0,
		chain_ratio := 0.55, already: Array[Node3D] = [], is_chain := false) -> Array[Node3D]:
	var hit_list: Array[Node3D] = []
	if manager == null or manager.player == null:
		return hit_list
	var source := ctx.get("target") as Node3D
	var dealt := float(ctx.get("dealt", 0.0))
	if dealt <= 0.0 or radius <= 0.0 or ratio <= 0.0:
		return hit_list
	# 中心点：优先用 ctx.origin（冲刺落地这种"没有源敌人"的水波），
	# 否则取被打中的那个敌人的位置。
	var origin: Vector3
	var has_origin := ctx.has("origin")
	if has_origin:
		origin = ctx.get("origin")
	elif is_instance_valid(source):
		origin = source.global_position
	else:
		return hit_list
	# 冷却只作用于第一层，连锁层不该被它挡掉。
	if not is_chain:
		var now := _clock
		var key := source.get_instance_id() if is_instance_valid(source) else _origin_key(origin)
		if now - float(_last_fire.get(key, -99.0)) < COOLDOWN:
			return hit_list
		if _last_fire.size() > 512:
			_last_fire.clear()
		_last_fire[key] = now
	var centre := origin + Vector3.UP * 0.9
	var has_fear := (source is Enemy and (source as Enemy).enemy_realm == &"fear")
	if not has_fear:
		for candidate: Node3D in manager.enemies():
			if not is_instance_valid(candidate) or (is_instance_valid(source) and candidate == source) or already.has(candidate):
				continue
			if candidate is Enemy and (candidate as Enemy).enemy_realm == &"fear" and candidate.global_position.distance_to(centre) <= radius:
				has_fear = true
				break
	var effective_radius := radius * 1.45 if has_fear else radius
	var next_chain_radius := maxf(chain_radius, radius) if (has_fear and not is_chain) else chain_radius
	var effective_chain_depth := (maxi(chain_depth, 0) + 1) if (has_fear and not is_chain) else chain_depth
	var parent := manager.player.get_parent()
	if parent != null:
		SorrowWaterFx.pool(parent, origin, effective_radius, 0.45)
		_spawn_ring(parent, Vector3(origin.x, origin.y + 0.18, origin.z),
			effective_radius * RING_SCALE, 0.5)
	var amount := dealt * ratio
	var spawned_counter_burst := false
	for enemy: Node3D in manager.enemies():
		if not is_instance_valid(enemy) or (is_instance_valid(source) and enemy == source) or already.has(enemy):
			continue
		if enemy.global_position.distance_to(centre) > effective_radius:
			continue
		var hit_amount := amount
		if enemy is Enemy and (enemy as Enemy).enemy_realm == &"fear":
			var fear_enemy := enemy as Enemy
			var fear_health := manager.health_of(fear_enemy)
			var is_fragile := fear_enemy.is_fear_fragile_swarm() \
				or (fear_enemy is FearWisp) \
				or (fear_health != null and fear_health.health <= 90.0)
			if is_fragile:
				hit_amount *= 1.60
				fear_enemy.on_sorrow_chain_counter(manager.player)
				fear_enemy.counter_trigger_log.append({
					"counter": &"sorrow_counters_fear",
					"source": manager.player,
					"bonus": 0.60,
				})
				if not spawned_counter_burst and parent != null:
					spawned_counter_burst = true
					RealmCounterVfx.spawn_counter_burst(parent, origin, &"sorrow_vs_fear", "潮涌清场 +60%")
		manager.apply_damage(enemy, hit_amount, {"tag": tag, "proc_depth": 2})
		hit_list.append(enemy)
		if hit_list.size() >= MAX_TARGETS:
			break
	# 连锁：每个被打中的敌人以自己为中心再炸一次（不会回头打已经中过的人）。
	if next_chain_radius > 0.0 and effective_chain_depth > 0 and not hit_list.is_empty():
		var seen: Array[Node3D] = already.duplicate()
		if is_instance_valid(source):
			seen.append(source)
		seen.append_array(hit_list)
		for enemy: Node3D in hit_list:
			if not is_instance_valid(enemy):
				continue
			# 已经被这一发打死的敌人不再作为波源：尸体位置不该再炸一圈。
			var alive := manager.health_of(enemy)
			if alive == null or alive.is_dead():
				continue
			burst(manager, {"target": enemy, "dealt": dealt, "proc_depth": 0},
				next_chain_radius, ratio * chain_ratio, tag,
				next_chain_radius, effective_chain_depth - 1, chain_ratio, seen, true)
	return hit_list


## 对外暴露的水环生成：泪爆的多层水环要用它。
static func spawn_ring_at(parent: Node, centre: Vector3, radius: float, seconds: float,
		tint := Color(0.06, 0.42, 0.95, 0.92)) -> void:
	_spawn_ring_tinted(parent, centre, radius, seconds, tint)


## 一圈贴地推开的蓝环，用悲伤领域的水波蓝（和场上敌人的波浪同色）。
static func _spawn_ring(parent: Node, origin: Vector3, radius: float, seconds: float) -> void:
	_spawn_ring_tinted(parent, origin, radius, seconds, Color(0.06, 0.42, 0.95, 0.92))


static func _spawn_ring_tinted(parent: Node, origin: Vector3, radius: float, seconds: float,
		tint: Color) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var seed_val := fmod(absf(origin.x * 3.7 + origin.z * 5.3 + radius * 1.9), 25.0)
	var deep := Color(tint.r * 0.14, tint.g * 0.24, tint.b * 0.34, 1.0)
	var crest := Color(minf(1.0, tint.r + 0.14), minf(1.0, tint.g + 0.28), minf(1.0, tint.b + 0.12), 1.0)
	var foam := Color(0.84, 0.96, 1.0, 1.0)

	# Layer 1 (Ground): Polar-UV fluid refraction ripple disc with Voronoi caustics,
	# screen-space stone refraction, foam crest erosion, and depth soft fade.
	# Keeps MeshInstance3D + exact name "SorrowSplashRing" for test contracts.
	var ring := MeshInstance3D.new()
	ring.name = "SorrowSplashRing"
	ring.mesh = BoonVfxStyle.ground_quad(radius * 1.70)
	var ripple_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
		"progress": 0.0,
		"time_offset": seed_val,
		"deep_color": deep,
		"crest_color": crest,
		"foam_color": foam,
		"refraction_strength": 0.024 if not is_prism else 0.032,
		"intensity": 1.06 if not is_prism else 1.16,
	})
	ring.material_override = ripple_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Layer 2 (Mid): Non-uniform 3D curling breaking wave crest ribbon with Fresnel silver glint.
	var crest_node := MeshInstance3D.new()
	crest_node.name = "SorrowBreakingCrest"
	var crest_h := clampf(radius * 0.22, 0.32, 0.78)
	crest_node.mesh = BoonVfxStyle.breaking_crest_ring_mesh(radius * 0.96, crest_h, 52)
	var crest_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_CREST, {
		"progress": 0.0,
		"time_offset": seed_val * 1.3,
		"deep_color": deep,
		"mid_color": crest,
		"crest_silver": foam,
		"curl_strength": 0.26 if not is_prism else 0.34,
		"intensity": 1.12 if not is_prism else 1.24,
	})
	crest_node.material_override = crest_mat
	crest_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crest_node.scale = Vector3(0.22, 0.55, 0.22)
	ring.add_child(crest_node)

	parent.add_child(ring)
	var ground_y := BoonVfxStyle.surface_y(parent, Vector3(origin.x, origin.y - 0.10, origin.z), 0.032)
	ring.global_position = Vector3(origin.x, ground_y, origin.z)

	var tween := ring.create_tween()
	tween.tween_method(func(p: float) -> void:
		if is_instance_valid(ripple_mat):
			ripple_mat.set_shader_parameter("progress", p)
		if is_instance_valid(crest_mat):
			crest_mat.set_shader_parameter("progress", p)
		if is_instance_valid(crest_node):
			var r_exp := lerpf(0.18, 1.06, pow(p, 0.72))
			var y_arc := 0.45 + 0.85 * sin(minf(1.0, p * 1.15) * PI)
			crest_node.scale = Vector3(r_exp, y_arc, r_exp)
			crest_node.rotation.y = p * (0.28 if not is_prism else 0.52),
		0.0, 1.0, seconds)
	tween.tween_callback(ring.queue_free)

	# Layer 3 (Top): Velocity-driven ballistic translucent water droplets & crystal mist flecks.
	var droplet_count := clampi(int(round(radius * 7.5)), 12, 26)
	if is_prism:
		droplet_count = mini(34, droplet_count + 6)
	BoonVfxParticles.spawn_burst(
		parent,
		Vector3(origin.x, origin.y, origin.z),
		droplet_count,
		seconds * 1.15,
		radius * 1.25,
		radius * 2.55,
		1.55,
		3.65,
		10.5,
		clampf(radius * 0.026, 0.036, 0.072),
		Color(0.78, 0.94, 1.0, 0.88),
		crest,
		1.45 if not is_prism else 2.25,
		seed_val,
		radius * 0.24,
		0.0,
		2.1)
