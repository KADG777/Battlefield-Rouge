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
## 视觉半径上限与缩放：环和地水只做清晰方向/爆发反馈，不按 20m 伤害半径无限放大糊屏。
const RING_SCALE := 0.54
const BASE_VISUAL_MIN := 1.35
const BASE_VISUAL_MAX := 3.60
const AERIAL_DROP_THRESHOLD := 2.40
const GROUND_PROBE_DEPTH := 16.0

static var _last_fire := {}
## 本帧的仿真时钟，由 SorrowEffect.tick 推进。
## 冷却不能读墙钟：暂停或慢放时墙钟照走，会让"0.18 秒"在实战里变成不可控的值。
static var _clock := 0.0


## 探测 origin 正下方是否存在可站立 WORLD 地面，区分接地目标与高空飞行目标。
static func probe_ground(parent: Node, origin: Vector3, fallback_ref_y := NAN) -> Dictionary:
	var result := {
		"grounded": true,
		"position": Vector3(origin.x, BoonVfxStyle.surface_y(parent, origin, 0.025), origin.z),
		"normal": Vector3.UP,
	}
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return result
	var vp := parent.get_viewport()
	var world := vp.world_3d if vp != null else null
	if world != null and world.direct_space_state != null:
		var from := origin + Vector3.UP * 0.85
		var to := origin - Vector3.UP * GROUND_PROBE_DEPTH
		var query := PhysicsRayQueryParameters3D.create(from, to, CollisionLayers.WORLD)
		var hit := world.direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var hit_normal: Vector3 = hit.normal
			if hit_normal.y > 0.5:
				var hit_pos: Vector3 = hit.position
				var drop := origin.y - hit_pos.y
				if drop > AERIAL_DROP_THRESHOLD:
					result.grounded = false
					result.position = origin
					result.normal = Vector3.UP
					return result
				var ground_y := BoonVfxStyle.surface_y(parent, hit_pos + Vector3.UP * 0.02, 0.025)
				result.grounded = true
				result.position = Vector3(origin.x, ground_y, origin.z)
				result.normal = hit_normal
				return result
	# 无 WORLD 碰撞体（如高空深渊或无地板单测场景）：仅在显著高于参考高度时判为高空。
	if not is_nan(fallback_ref_y) and origin.y - fallback_ref_y > 2.2:
		result.grounded = false
		result.position = origin
		result.normal = Vector3.UP
	return result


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
		chain_ratio := 0.55, already: Array[Node3D] = [], is_chain := false,
		bypass_cooldown := false, suppress_vfx := false) -> Array[Node3D]:
	var res := burst_ex(manager, ctx, radius, ratio, tag, chain_radius, chain_depth,
		chain_ratio, already, is_chain, bypass_cooldown, suppress_vfx)
	return res.hit_list as Array[Node3D]


## 完整返回体版本：向调用方暴露是否实际触发、统一锚点与有效半径，避免双中心或冷却空耗。
static func burst_ex(manager: BoonManager, ctx: Dictionary, radius: float, ratio: float,
		tag: StringName, chain_radius := 0.0, chain_depth := 0,
		chain_ratio := 0.55, already: Array[Node3D] = [], is_chain := false,
		bypass_cooldown := false, suppress_vfx := false) -> Dictionary:
	var hit_list: Array[Node3D] = []
	var empty_result := {
		"fired": false,
		"origin": Vector3.ZERO,
		"impact": Vector3.ZERO,
		"effective_radius": 0.0,
		"hit_list": hit_list,
	}
	if manager == null or manager.player == null:
		return empty_result
	var source := ctx.get("target") as Node3D
	var dealt := float(ctx.get("dealt", 0.0))
	if dealt <= 0.0 or radius <= 0.0 or ratio <= 0.0:
		return empty_result
	# 中心点：优先用 ctx.origin（冲刺落地这种"没有源敌人"的水波），
	# 否则取被打中的那个敌人的位置，绝不隐式回退到玩家脚下。
	var origin: Vector3
	if ctx.has("origin") and ctx.get("origin") is Vector3:
		origin = ctx.get("origin")
	elif is_instance_valid(source):
		origin = source.global_position
	elif ctx.has("position") and ctx.get("position") is Vector3:
		origin = ctx.get("position")
	else:
		return empty_result
	var impact_pos: Vector3 = ctx.get("position") if (ctx.has("position") and ctx.get("position") is Vector3) else (origin + Vector3.UP * 0.9)
	# 冷却只作用于第一层，连锁层或满层泪爆（bypass_cooldown）不被普通冷却挡掉，
	# 但触发后仍刷新 _last_fire 以防止同帧霰弹多弹丸/连发重复触发普通水波。
	if not is_chain:
		var now := _clock
		var key := source.get_instance_id() if is_instance_valid(source) else _origin_key(origin)
		if not bypass_cooldown and now - float(_last_fire.get(key, -99.0)) < COOLDOWN:
			return empty_result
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
	if parent != null and not suppress_vfx:
		var ground := probe_ground(parent, origin, manager.player.global_position.y)
		var visual_r := clampf(effective_radius * RING_SCALE, BASE_VISUAL_MIN, BASE_VISUAL_MAX)
		var cam_factor := BoonVfxStyle.camera_proximity_factor(parent, impact_pos)
		if bool(ground.grounded):
			var ground_pos: Vector3 = ground.position
			var ground_normal: Vector3 = ground.normal
			SorrowWaterFx.pool(parent, ground_pos, minf(visual_r * 0.72, 2.2), 0.38,
				lerpf(0.38, 0.65, cam_factor), ground_normal)
			_spawn_ring_tinted(parent, ground_pos, visual_r, 0.44, Color(0.08, 0.48, 0.95, 0.84),
				lerpf(0.38, 0.72, cam_factor), true, true, ground_normal, true)
		else:
			var aerial_r := clampf(visual_r * 0.46, 0.85, 1.55)
			_spawn_ring_tinted(parent, impact_pos, aerial_r, 0.38, Color(0.14, 0.58, 0.98, 0.80),
				lerpf(0.34, 0.64, cam_factor), false, true, Vector3.UP, true, true)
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
	return {
		"fired": true,
		"origin": origin,
		"impact": impact_pos,
		"effective_radius": effective_radius,
		"hit_list": hit_list,
	}


## 对外暴露的水环生成：泪爆与高空晶环共用。
static func spawn_ring_at(parent: Node, centre: Vector3, radius: float, seconds: float,
		tint := Color(0.06, 0.42, 0.95, 0.86), alpha_scale := 1.0,
		with_crest := true, spawn_droplets := true,
		ground_normal := Vector3.UP, already_grounded := false, is_aerial := false) -> void:
	_spawn_ring_tinted(parent, centre, radius, seconds, tint, alpha_scale,
		with_crest, spawn_droplets, ground_normal, already_grounded, is_aerial)


## 一圈贴地推开的蓝环，用悲伤领域的水波蓝（和场上敌人的波浪同色）。
static func _spawn_ring(parent: Node, origin: Vector3, radius: float, seconds: float) -> void:
	_spawn_ring_tinted(parent, origin, radius, seconds, Color(0.06, 0.42, 0.95, 0.86))


static func _spawn_ring_tinted(parent: Node, origin: Vector3, radius: float, seconds: float,
		tint: Color, alpha_scale := 1.0, with_crest := true, spawn_droplets := true,
		ground_normal := Vector3.UP, already_grounded := false, is_aerial := false) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var visual_r := clampf(radius, 0.45, 5.4)
	var place_pos := origin
	var place_normal := ground_normal
	var grounded := not is_aerial
	if not already_grounded and not is_aerial:
		var probed := probe_ground(parent, origin)
		grounded = bool(probed.grounded)
		place_pos = probed.position as Vector3
		place_normal = probed.normal as Vector3
	var cam_factor := BoonVfxStyle.camera_proximity_factor(parent, place_pos)
	var eff_alpha := clampf(alpha_scale * clampf(tint.a, 0.35, 1.0), 0.16, 1.0)
	var seed_val := fmod(absf(place_pos.x * 3.7 + place_pos.z * 5.3 + visual_r * 1.9), 25.0)
	var deep := Color(tint.r * 0.14, tint.g * 0.24, tint.b * 0.34, 1.0)
	var crest := Color(minf(1.0, tint.r + 0.14), minf(1.0, tint.g + 0.28), minf(1.0, tint.b + 0.12), 1.0)
	var foam := Color(0.84, 0.96, 1.0, 1.0)

	# Layer 1 (Ground): Polar-UV fluid refraction ripple disc with Voronoi caustics,
	# screen-space stone refraction, foam crest erosion, and depth soft fade.
	# Keeps MeshInstance3D + exact name "SorrowSplashRing" for test contracts.
	var ring := MeshInstance3D.new()
	ring.name = "SorrowSplashRing"
	ring.mesh = BoonVfxStyle.ground_quad(visual_r * 1.38)
	var ripple_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
		"progress": 0.0,
		"time_offset": seed_val,
		"deep_color": deep,
		"crest_color": crest,
		"foam_color": foam,
		"refraction_strength": (0.018 if not is_prism else 0.024) * lerpf(0.45, 1.0, cam_factor),
		"intensity": (0.98 if not is_prism else 1.12) * lerpf(0.76, 1.0, cam_factor),
		"alpha_scale": eff_alpha,
	})
	ring.material_override = ripple_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Layer 2 (Mid): Low-profile 3D curling breaking wave crest ribbon with Fresnel silver glint.
	var crest_node: MeshInstance3D = null
	var crest_mat: ShaderMaterial = null
	if with_crest and grounded:
		crest_node = MeshInstance3D.new()
		crest_node.name = "SorrowBreakingCrest"
		var crest_h := clampf(visual_r * 0.10, 0.14, 0.36) * lerpf(0.45, 1.0, cam_factor)
		crest_node.mesh = BoonVfxStyle.breaking_crest_ring_mesh(visual_r * 0.88, crest_h, 48)
		crest_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_CREST, {
			"progress": 0.0,
			"time_offset": seed_val * 1.3,
			"deep_color": deep,
			"mid_color": crest,
			"crest_silver": foam,
			"curl_strength": 0.18 if not is_prism else 0.24,
			"intensity": (0.96 if not is_prism else 1.10) * lerpf(0.72, 1.0, cam_factor),
			"alpha_scale": eff_alpha * lerpf(0.50, 0.86, cam_factor),
		})
		crest_node.material_override = crest_mat
		crest_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crest_node.scale = Vector3(0.22, 0.50, 0.22)
		ring.add_child(crest_node)

	parent.add_child(ring)
	var ring_y := BoonVfxStyle.surface_y(parent, place_pos + Vector3.UP * 0.04, 0.042) if grounded else place_pos.y
	ring.global_position = Vector3(place_pos.x, ring_y, place_pos.z)
	if grounded:
		BoonVfxStyle.orient_to_normal(ring, place_normal)

	var tween := ring.create_tween()
	tween.tween_method(func(p: float) -> void:
		if is_instance_valid(ripple_mat):
			ripple_mat.set_shader_parameter("progress", p)
		if is_instance_valid(crest_mat):
			crest_mat.set_shader_parameter("progress", p)
		if is_instance_valid(crest_node):
			var r_exp := lerpf(0.20, 1.04, pow(p, 0.72))
			var y_arc := 0.38 + 0.62 * sin(minf(1.0, p * 1.15) * PI)
			crest_node.scale = Vector3(r_exp, y_arc, r_exp)
			crest_node.rotation.y = p * (0.24 if not is_prism else 0.42),
		0.0, 1.0, seconds)
	tween.tween_callback(ring.queue_free)

	# Layer 3 (Top): Restrained translucent crystal droplets (never eye-height clutter).
	if spawn_droplets:
		var droplet_count := clampi(int(round(visual_r * 3.2)), 6, 12)
		if is_prism:
			droplet_count = mini(15, droplet_count + 3)
		var drop_alpha := lerpf(0.32, 0.62, cam_factor) * eff_alpha
		BoonVfxParticles.spawn_burst(
			parent,
			Vector3(place_pos.x, ring_y + 0.08, place_pos.z),
			droplet_count,
			seconds * 1.05,
			visual_r * 0.90,
			visual_r * 1.85,
			1.10,
			2.45,
			10.8,
			clampf(visual_r * 0.013, 0.024, 0.042) * lerpf(0.70, 1.0, cam_factor),
			Color(0.80, 0.95, 1.0, drop_alpha),
			crest,
			(1.15 if not is_prism else 1.55) * lerpf(0.70, 1.0, cam_factor),
			seed_val,
			visual_r * 0.22,
			0.0,
			1.85)
