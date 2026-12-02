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
	var parent := manager.player.get_parent()
	if parent != null:
		SorrowWaterFx.pool(parent, origin, radius, 0.45)
		_spawn_ring(parent, Vector3(origin.x, origin.y + 0.18, origin.z),
			radius * RING_SCALE, 0.5)
	var amount := dealt * ratio
	for enemy: Node3D in manager.enemies():
		if not is_instance_valid(enemy) or (is_instance_valid(source) and enemy == source) or already.has(enemy):
			continue
		if enemy.global_position.distance_to(centre) > radius:
			continue
		manager.apply_damage(enemy, amount, {"tag": tag, "proc_depth": 2})
		hit_list.append(enemy)
		if hit_list.size() >= MAX_TARGETS:
			break
	# 连锁：每个被打中的敌人以自己为中心再炸一次（不会回头打已经中过的人）。
	if chain_radius > 0.0 and chain_depth > 0 and not hit_list.is_empty():
		var seen: Array[Node3D] = already.duplicate()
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
				chain_radius, ratio * chain_ratio, tag,
				chain_radius, chain_depth - 1, chain_ratio, seen, true)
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
	var ring := MeshInstance3D.new()
	ring.name = "SorrowSplashRing"
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 0.90
	torus.outer_radius = radius
	torus.rings = 48
	torus.ring_segments = 6
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = tint
	mat.emission_enabled = true
	mat.emission = Color(tint.r, tint.g, tint.b)
	mat.emission_energy_multiplier = 0.7
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	ring.global_position = origin
	ring.scale = Vector3(0.25, 1.0, 0.25)
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3.ONE, seconds) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, seconds) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(ring.queue_free)
