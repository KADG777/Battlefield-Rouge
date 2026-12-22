class_name RealmVoid
extends Node3D
## 四领域共用的坠落边界。
##
## 玩家掉出战场：先结算固定 20 点真实生命伤害；若仍存活（血量足够或被复活机制救回），
## 再送回上一次站得稳的位置并发出 `recovered`；若本次坠落致死，保留深渊坠落坐标与惯性
## 速度（绝不传回桥面），发出 `fatal_fall` 交由深渊坠落死亡演出接管。复活天赋可在本次
## 坠落罚伤致死时拦截：先播深渊坠落演出，再由过场送回安全地面重组。
## 其它角色（敌人）掉出去：直接死亡——走 environmental_fatal，绕过护盾、无敌与
## 伤害缓冲，因此不会出现"掉下去还活着"的敌人。

signal recovered
signal fatal_fall(body: Node3D)

const FALL_DAMAGE := 20.0
## 安全点复检间隔：每 0.15 秒确认一次脚下是否仍然有稳定支撑。
const SAFE_CHECK_INTERVAL := 0.15
## 安全点距离任何缺口/边缘的最小余量（米）：避免把平台边沿记成归位点，
## 否则坠落后被送回边沿，按住前进键会立刻再次掉下去。
const SAFE_MARGIN := 1.2
## 九点稳固地面校验按大余量优先逐级放宽：窄桥/窄台阶上 1.2m 过不去时
## 仍可退到 0.6m / 0m 记录落脚点，不会把安全点丢到很早以前的远处。
const SAFE_MARGINS: Array[float] = [SAFE_MARGIN, 0.6, 0.0]
## 当前落脚点离上次记录点超过它时，即使新点余量更小（走到窄桥/窄台阶）也立即改记新点。
const SAFE_RELOCATE_DISTANCE := 1.5

## 相对本节点父级原点的高度线；低于它就算坠落。
@export var fall_height := -12.0
## 兜底体积，盖住这条高度线下方，防止高速下坠穿过。
@export var bounds_size := Vector3(180.0, 8.0, 180.0)
@export var bounds_depth := -16.0
## 找不到可用安全点时退回的位置（几何空间坐标）。
@export var spawn_fallback := Vector3(0.0, 0.0, 16.0)
## 可选落点过滤：返回 false 的地面（如暴怒 Boss 谷地的熔岩槽底）既不记为
## 安全平台，也不会被选作坠落后的归位点。
var safe_floor_validator: Callable

var player: Player
var _safe_position := Vector3.INF
var _safe_margin := -1.0
var _safe_check_left := 0.0
var _recover_pending := false
var _recover_cooldown := 0.0
var _revive_hold := false
var abyss: Area3D


func _ready() -> void:
	abyss = Area3D.new()
	abyss.name = "FallVoid"
	abyss.collision_layer = 0
	abyss.collision_mask = CollisionLayers.ACTORS | CollisionLayers.ENEMIES
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = bounds_size
	collision.shape = box
	abyss.add_child(collision)
	abyss.position = Vector3(0.0, bounds_depth, 0.0)
	add_child(abyss)
	abyss.body_entered.connect(_on_body_entered)
	_reset_safe_position()


func setup(value: Player) -> void:
	player = value
	_reset_safe_position()


func safe_position() -> Vector3:
	return _safe_position


func _reset_safe_position() -> void:
	_safe_position = _origin() + spawn_fallback + Vector3.UP * 0.12
	_safe_margin = -1.0


func _origin() -> Vector3:
	var parent := get_parent() as Node3D
	return parent.global_position if is_instance_valid(parent) else Vector3.ZERO


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		_queue_recovery(body as Player)
		return
	_fatal_fall(body)


func _physics_process(delta: float) -> void:
	_recover_cooldown = maxf(0.0, _recover_cooldown - delta)
	if not is_instance_valid(player) or player.health.is_dead() or player.cinematic_locked:
		return
	_safe_check_left -= delta
	# 高度线兜底：Area 只报一次进入，快速穿过或从侧面掉出去都还能被抓到。
	if player.global_position.y <= _origin().y + fall_height:
		_queue_recovery(player)
	elif _safe_check_left <= 0.0:
		_safe_check_left = SAFE_CHECK_INTERVAL
		_remember_safe_floor()


func _queue_recovery(value: Player) -> void:
	if _recover_pending or _recover_cooldown > 0.0 or value.health.is_dead() or value.cinematic_locked:
		return
	_recover_pending = true
	_recover_cooldown = 0.3
	_recover_player.call_deferred(weakref(value))


## 领域内低于主平台的坠落区域（如熔岩槽）可调用它，复用同一套固定坠落代价：
## 扣 30 点真实生命并送回上次稳定平台；致命时照常触发复活拦截 / 深渊坠落演出。
func queue_fall_penalty(value: Player) -> void:
	if not is_instance_valid(value):
		return
	_queue_recovery(value)


## Called when a revival guard intercepted this fall's lethal penalty: the
## revive cinematic plays the abyss plunge from the falling position and
## returns the player to solid ground at the shatter -> reassembly handoff.
func begin_revive_hold() -> void:
	_revive_hold = true


func cancel_revive_hold() -> void:
	_revive_hold = false


## Hands a revived player back to solid ground (same landing as a survived fall).
func return_revived_player(value: Player) -> void:
	_revive_hold = false
	if not is_instance_valid(value) or value.health.is_dead():
		return
	if value.has_meta(&"abyss_fall_velocity"):
		value.remove_meta(&"abyss_fall_velocity")
	value.recover_from_fall(_resolve_landing(), true)
	recovered.emit()


func _recover_player(reference: WeakRef) -> void:
	var value := reference.get_ref() as Player
	if is_instance_valid(value) and not value.health.is_dead():
		# Capture real plunge momentum before fatal damage zeros player.velocity.
		value.set_meta(&"abyss_fall_velocity", value.velocity)
		value.health.apply_damage(FALL_DAMAGE, Hitbox.BodyPart.BODY, null,
			{"environmental_penalty": true, "true_damage": true, "tag": &"abyss"})
		if not is_instance_valid(value):
			_recover_pending = false
			return
		if value.health.is_dead():
			fatal_fall.emit(value)
		elif _revive_hold:
			# The revive cinematic owns the abyss plunge death presentation from
			# here and calls return_revived_player() after the shatter handoff.
			pass
		else:
			if value.has_meta(&"abyss_fall_velocity"):
				value.remove_meta(&"abyss_fall_velocity")
			value.recover_from_fall(_resolve_landing(), true)
			recovered.emit()
	_recover_pending = false


func _resolve_landing() -> Vector3:
	var landing := _safe_position
	if landing != Vector3.INF and _landing_clear(landing) and _is_safe_floor(landing) \
			and _firm_margin(landing - Vector3.UP * 0.12) >= 0.0:
		return landing
	var base := _origin() + spawn_fallback + Vector3.UP * 0.12
	for margin in SAFE_MARGINS:
		for offset in [Vector3.ZERO, Vector3(-2, 0, 0), Vector3(2, 0, 0), Vector3(0, 0, -2),
				Vector3(0, 0, 2), Vector3(-2, 0, -2), Vector3(2, 0, -2), Vector3(-2, 0, 2),
				Vector3(2, 0, 2)]:
			var candidate: Vector3 = base + offset
			if _landing_clear(candidate) and _is_safe_floor(candidate) \
					and _has_firm_floor(candidate - Vector3.UP * 0.12, margin):
				return candidate
	return base


## 返回 point 能通过的最大安全余量（SAFE_MARGINS 顺序）；完全不通过返回 -1。
func _firm_margin(point: Vector3) -> float:
	for margin in SAFE_MARGINS:
		if _has_firm_floor(point, margin):
			return margin
	return -1.0


func _is_safe_floor(point: Vector3) -> bool:
	return not safe_floor_validator.is_valid() or bool(safe_floor_validator.call(point))


## 以 point（脚底位置）为中心、radius 为半径的九点（中心 + 八方向）是否都有
## 朝上的 WORLD 支撑，用来确保归位点离平台边缘有余量、不是孤立的小落脚点。
func _has_firm_floor(point: Vector3, radius: float) -> bool:
	var offsets: Array[Vector3] = [Vector3.ZERO]
	if radius > 0.001:
		for i in 8:
			var angle := TAU * float(i) / 8.0
			offsets.append(Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
	for offset in offsets:
		if not _floor_ray(point + offset):
			return false
	return true


## 朝上的实体地面支撑探测。拼缝正上方（例如两块地板接缝）垂直射线可能命中
## 竖缝侧面，因此失败时围绕该点做 1cm 微偏重试；真实缺口仍会全部失败。
func _floor_ray(foot: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	for jitter in [Vector3.ZERO, Vector3(0.01, 0, 0), Vector3(-0.01, 0, 0),
			Vector3(0, 0, 0.01), Vector3(0, 0, -0.01)]:
		var origin: Vector3 = foot + jitter
		var ray := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 0.42,
			origin - Vector3.UP * 0.38, CollisionLayers.WORLD)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty() and hit.collider is StaticBody3D and hit.normal.y >= 0.8:
			return true
	return false


## 落点必须踩得住：脚下有 WORLD 支撑且法线朝上，胶囊体积不与世界或敌人重叠。
func _landing_clear(point: Vector3) -> bool:
	var support := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.2,
		point - Vector3.UP * 0.5, CollisionLayers.WORLD)
	var ground := get_world_3d().direct_space_state.intersect_ray(support)
	if ground.is_empty() or not ground.collider is StaticBody3D or ground.normal.y < 0.8:
		return false
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = point + Vector3.UP * 0.9
	query.collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMIES
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## 只记录整块稳定地面：中心与八方向 SAFE_MARGIN 范围内都有支撑，
## 保证归位点不在平台边沿，避免送回后立刻又走出缺口。
func _remember_safe_floor() -> void:
	if not is_instance_valid(player) or not player.is_on_floor():
		return
	var feet := player.global_position
	if not _is_safe_floor(feet + Vector3.UP * 0.12):
		return
	var margin := _firm_margin(feet)
	if margin < 0.0:
		return
	var candidate := feet + Vector3.UP * 0.12
	# 大平台上优先保住离边缘远的安全点（不会越走越贴边）；走到窄桥/窄台阶时
	# 距离超过 SAFE_RELOCATE_DISTANCE 就接受较小余量的新落脚点，避免被送回旧平台。
	if _safe_margin >= 0.0 and margin < _safe_margin \
			and candidate.distance_to(_safe_position) <= SAFE_RELOCATE_DISTANCE:
		return
	_safe_position = candidate
	_safe_margin = margin


func _fatal_fall(body: Node3D) -> void:
	var hp := body.get_node_or_null("Health") as Health
	if hp == null or hp.is_dead():
		return
	hp.apply_damage(hp.max_health + hp.health + hp.shield_points + 1000.0,
		Hitbox.BodyPart.BODY, null,
		{"environmental_fatal": true, "true_damage": true, "tag": &"abyss"})
	fatal_fall.emit(body)
