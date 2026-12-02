class_name SorrowEffect
extends BoonEffect
const GUN := "sorrow_gun_needles"
const BLADE := "sorrow_blade_tide"
const DASH := "sorrow_dash_ribbon"
var states: Dictionary = {}
var tears: Array[TearCrystal] = []
var waters: Array[Dictionary] = []
var _wet_time: Dictionary = {}
var _dashing := false
var _last_dash := Vector3.ZERO
var _water_boost := false
var _visuals: Array[Node3D] = []
var _traits: SorrowTraits
## 泪晶蓄能：捡满 CHARGE_MAX 颗，下一发水波升级成泪爆。
const CHARGE_MAX := 3
const TEAR_BURST_RADIUS := 2.0
const TEAR_BURST_RATIO := 2.5
var _charge := 0
## 泪晶掉落的全局冷却（秒）：一次水波炸死一群也只吐一颗。
const TEAR_DROP_SECONDS := 1.0
## 身上至少这么多层溶蚀，死亡时也掉泪晶（不必是水波杀的）。
const TEAR_DROP_MIN_LAYERS := 2
var _tear_drop_cooldown := 0.0
## 08 潮汐牵引：捡泪晶攒下的下一发伤害加成（层数）。
var _tear_bonus := 0
## 04 泪海：水波击杀留下的水潭（字典数组）。
var _pools: Array[Dictionary] = []
## 泪晶自动飞行的开关：正式玩法恒开，单元测试里关掉以便逐帧核对行为。
var tear_magnet := true


func setup(value: BoonManager) -> void:
	super.setup(value)
	_traits = SorrowTraits.new()
	_traits.setup(self)


func parameter(id: String, key: String, fallback: float) -> float:
	var data := manager.get_boon(id)
	if data == null and id == GUN:
		for core_id: String in [BLADE, DASH]:
			if manager.has(core_id):
				data = manager.get_boon(core_id)
				break
	return float(data.parameters.get(key, fallback)) if data != null else fallback


func on_event(event: StringName, ctx: Dictionary) -> void:
	_traits.on_event(event, ctx)
	_prune_transients()
	match event:
		&"hit_after":
			if int(ctx.get("proc_depth", 0)) > 0 or float(ctx.get("dealt", 0.0)) <= 0.0:
				return
			if ctx.get("kind") == &"gun" and manager.has(GUN):
				add_erosion(ctx.get("target"), 1, ctx)
				# Start the corrosion streak at the model muzzle; the weapon node
				# itself sits at the camera, which read as "blue from the screen centre".
				_visuals.append(SorrowWaterFx.streak(manager.player.get_parent(),
					manager.weapon._muzzle_position(manager.weapon.global_position), ctx.position))
			# 悲伤扩散：命中就在目标身上溅开一圈水波，环里的其他敌人一起受伤。
			# 不看层数、不看血量，所以集火一只脆皮也能感受到它在往外渗。
			if ctx.get("kind") == &"gun" and manager.has(GUN):
				_cast_splash(ctx, GUN)
			elif ctx.get("kind") == &"blade" and manager.has(BLADE):
				_cast_splash(ctx, BLADE)
		&"enemy_damage_before":
			var layers := erosion_layers(ctx.get("target"))
			if layers > 0:
				ctx.damage = float(ctx.damage) * (1.0 + 0.1 * layers)
		&"blade_struck":
			if manager.has(BLADE):
				_clear_front_projectiles(ctx)
		&"dash_started":
			if manager.has(DASH):
				_dashing = true
				_last_dash = ctx.position
		&"dash_finished":
			if _dashing:
				_dashing = false
				_cast_dash_splash(ctx)
		&"enemy_killed":
			var enemy := ctx.get("enemy") as Node3D
			if is_instance_valid(enemy):
				# 泪晶只由水波生产：这一下必须是水波溅死的才掉。
				# 全局 1 秒冷却——不然一次泪爆炸死十只会吐出十颗，蓄能瞬间满，
				# 泪爆自己就能无限转起来。
				var by_splash := String(ctx.get("tag", "")) == "sorrow_splash" \
					or String(ctx.get("tag", "")) == "sorrow_splash_hit"
				# 04 泪海：被水波炸死的地方留一小片水潭。
				if by_splash and manager.has("sorrow_abyss"):
					_open_pool(enemy.global_position)
				# 泪晶的两条来源：被水波炸死，或者身上泡着至少两层溶蚀。
				# 两者都受 1 秒全局冷却，不然一次群杀会自己无限转。
				var soaked := erosion_layers(enemy) >= TEAR_DROP_MIN_LAYERS
				if by_splash or soaked:
					if _tear_drop_cooldown <= 0.0:
						spawn_tear(enemy.global_position, 1, {"enemy": enemy, "reason": &"death"})
						_tear_drop_cooldown = TEAR_DROP_SECONDS
				if erosion_layers(enemy) > 0:
					_remove_state(enemy.get_instance_id())


func tick(delta: float) -> void:
	# 水波的逐目标冷却与蓄能条呼吸都吃这个仿真时钟，不吃墙钟。
	SorrowSplash.advance_clock(delta)
	_tear_drop_cooldown = maxf(0.0, _tear_drop_cooldown - delta)
	_traits.tick(delta)
	if manager.health.is_dead():
		return
	_prune_transients()
	for key: int in states.keys():
		if not states.has(key):
			continue
		var status = states.get(key)
		if not is_instance_valid(status) or not status.active or not is_instance_valid(status.target) or not _alive(status.target):
			_remove_state(key)
			continue
		var time_scale := float(status.target.get("boon_time_scale")) if "boon_time_scale" in status.target else 1.0
		status.advance(delta * time_scale)
	if _dashing:
		_last_dash = manager.player.global_position
	_tick_water(delta)
	_tick_pools(delta)
	_tick_charge_bar()
	for tear: TearCrystal in tears.duplicate():
		if not is_instance_valid(tear) or tear.consumed:
			continue
		tear.advance(delta)
		# 泪晶自己飞向玩家：捡东西不该打断走位。
		_fly_tear(tear, delta)
		if tear.age >= 0.2 and tear.global_position.distance_to(manager.player.global_position + Vector3.UP * 0.3) <= tear.pickup_radius and manager.line_clear(tear.global_position, manager.player.global_position + Vector3.UP * 0.6):
			_pickup(tear)
	tears = tears.filter(func(tear): return is_instance_valid(tear) and not tear.consumed)
	_visuals = _visuals.filter(func(item): return is_instance_valid(item))




## 泪晶蓄能条：挂在第一人称相机前方的一排三格，攒满一格亮一格。
## 世界空间挂在玩家头顶没用——第一人称根本看不见自己头顶。
const CHARGE_BAR_LOCAL := Vector3(0.052, 0.034, -0.10)
const CHARGE_PIP_GAP := 0.017
const CHARGE_LIT := Color(0.45, 0.92, 1.0, 1.0)
const CHARGE_DIM := Color(0.30, 0.60, 0.92, 0.9)

var _charge_bar: Node3D
var _charge_pips: Array[MeshInstance3D] = []


## 蓄能条挂在枪身上——第一人称下枪是唯一一直看得见的东西。
func _mount_node() -> Node3D:
	if manager.player == null:
		return null
	var camera := manager.player.get_node_or_null("Head/Camera3D") as Node3D
	if camera == null:
		return null
	var weapon := camera.get_node_or_null("Weapon")
	if weapon != null:
		var view = weapon.get("_view")
		if view is Node3D:
			return view as Node3D
	return camera


func _ensure_charge_bar() -> void:
	if is_instance_valid(_charge_bar):
		return
	var mount := _mount_node()
	if mount == null:
		return
	_charge_bar = Node3D.new()
	_charge_bar.name = "TearChargeBar"
	mount.add_child(_charge_bar)
	_charge_bar.position = CHARGE_BAR_LOCAL
	for index in CHARGE_MAX:
		var pip := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.012, 0.005, 0.003)
		pip.mesh = box
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = CHARGE_DIM
		# 不被枪体遮挡：进度条永远画在最前，靠在枪上也不会被枪管吃掉。
		mat.no_depth_test = true
		pip.material_override = mat
		# 横排：竖排会沿着视线方向叠在一起，看起来只剩一颗。
		pip.position = Vector3((float(index) - float(CHARGE_MAX - 1) * 0.5) * CHARGE_PIP_GAP, 0, 0)
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_charge_bar.add_child(pip)
		_charge_pips.append(pip)
	_refresh_charge_bar()


func _refresh_charge_bar() -> void:
	for index in _charge_pips.size():
		var mat := _charge_pips[index].material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = CHARGE_LIT if index < _charge else CHARGE_DIM
		_charge_pips[index].scale = Vector3.ONE


func _tick_charge_bar() -> void:
	if not manager.has(GUN) and not manager.has(BLADE):
		if is_instance_valid(_charge_bar):
			_charge_bar.visible = false
		return
	_ensure_charge_bar()
	if not is_instance_valid(_charge_bar) or manager.player == null:
		return
	_charge_bar.visible = not manager.health.is_dead()
	_charge_bar.position = CHARGE_BAR_LOCAL
	# 满格时整条轻轻呼吸，提示"可以打了"。
	var pulse := 1.0
	if _charge >= CHARGE_MAX:
		pulse = 1.0 + sin(SorrowSplash._clock * 8.0) * 0.12
	_charge_bar.scale = Vector3(pulse, pulse, pulse)


## 泪爆的表现：四层错时水环 + 一次大范围亮闪。
## 只用水环——之前那根"水柱"是 PrismMesh，按半径放大后会变成一根
## 20 米高的蓝色长方体挡在面前，比什么都难看。
func _play_tear_burst_fx(centre: Vector3, radius: float) -> void:
	var parent := manager.player.get_parent()
	if parent == null:
		return
	manager.feedback(centre, ErosionStatus.CYAN, 3.2)
	for index in 4:
		var delay := float(index) * 0.09
		var ring_radius := radius * (0.85 + float(index) * 0.24)
		var tint := Color(0.10, 0.55, 0.90, 0.95 - float(index) * 0.17)
		var timer := manager.player.get_tree().create_timer(delay)
		timer.timeout.connect(func() -> void:
			SorrowSplash.spawn_ring_at(parent, centre, ring_radius, 0.6, tint))



## 泪晶主动飞向玩家：捡东西不该打断走位。
func _fly_tear(tear: TearCrystal, delta: float) -> void:
	if not tear_magnet or tear.age < 0.35:
		return
	var goal := manager.player.global_position + Vector3.UP * 0.8
	var to_goal := goal - tear.global_position
	var distance := to_goal.length()
	if distance < 0.05:
		return
	var speed := maxf(3.0, 9.0 - distance * 0.6)
	tear.global_position += to_goal / distance * speed * delta


## 水波的统一入口。三件事在这里汇合：
##   泪晶攒满三层 → 这一发升级成「泪爆」（半径 ×2、伤害 ×2.5）
##   07 涨潮     → 半径 ×1.6，并且命中后以每个被命中者为中心再炸一次（4.5 米）
##   05 潮涌     → 一次命中 2 个以上回 10 血
func _cast_splash(ctx: Dictionary, card: String) -> void:
	var radius := parameter(card, "splash_radius", 0.0)
	var ratio := parameter(card, "splash_ratio", 0.0)
	if radius <= 0.0 or ratio <= 0.0:
		return
	# 07 涨潮：水波变大，且每个被打中的敌人都变成新的波源。
	var chain_radius := 0.0
	var chain_depth := 0
	if manager.has("sorrow_flood") and parameter("sorrow_flood", "splash_radius_scale", 1.0) > 0.0:
		radius *= parameter("sorrow_flood", "splash_radius_scale", 1.0)
		chain_radius = parameter("sorrow_flood", "splash_chain_radius", 0.0)
		chain_depth = int(parameter("sorrow_flood", "splash_chain_depth", 0.0))
	var upgraded := _charge >= CHARGE_MAX
	if upgraded:
		radius *= TEAR_BURST_RADIUS
		ratio *= TEAR_BURST_RATIO
	# 08 潮汐牵引：每捡一颗泪晶，这一发就再强 10%（最多 5 层）。
	if manager.has("sorrow_gravity") and _tear_bonus > 0:
		ratio *= 1.0 + parameter("sorrow_gravity", "splash_bonus_per_tear", 0.1) * float(_tear_bonus)
	var hit_list := SorrowSplash.burst(manager, ctx, radius, ratio, &"sorrow_splash",
		chain_radius, chain_depth)
	if _tear_bonus > 0:
		_tear_bonus = 0
	# 10 浸透：水波把溶蚀层一并铺开。
	if manager.has("sorrow_pressure"):
		var splash_layers := int(parameter("sorrow_pressure", "splash_layers", 0.0))
		if splash_layers > 0:
			for enemy: Node3D in hit_list:
				add_erosion(enemy, splash_layers, {"proc_depth": 1, "tag": &"sorrow_splash"})
	# 12 溺毙：已经泡在水里的敌人，被水波再打一次要吃更多的痛。
	if manager.has("sorrow_suffocation"):
		var extra := parameter("sorrow_suffocation", "splash_bonus", 0.0)
		if extra > 0.0:
			for enemy: Node3D in hit_list:
				if erosion_layers(enemy) > 0:
					manager.apply_damage(enemy, float(ctx.get("dealt", 0.0)) * ratio * extra,
						{"tag": &"sorrow_splash_deep", "proc_depth": 2})
	# 05 潮涌：一次扫到两个以上就回血。
	if manager.has("sorrow_buffer") and hit_list.size() >= 2:
		var pool := manager.health_of(manager.player)
		if pool != null:
			# 扫到 2 个回 5 血，之后每多 1 个再加 3 点。
			var extra := float(hit_list.size() - 2) * parameter("sorrow_buffer", "splash_heal_extra", 3.0)
			pool.health = minf(pool.health + parameter("sorrow_buffer", "splash_heal", 5.0) + extra, pool.max_health)
	# 被水波打死的人在原地掉一颗泪晶（1 秒全局冷却）。
	# 这一条不能靠 enemy_killed 事件的 tag——那个信号只带敌人本身，拿不到伤害来源。
	for enemy: Node3D in hit_list:
		if not is_instance_valid(enemy):
			continue
		var dead := manager.health_of(enemy)
		if dead == null or not dead.is_dead():
			continue
		if _tear_drop_cooldown <= 0.0:
			spawn_tear(enemy.global_position, 1, {"enemy": enemy, "reason": &"splash_kill"})
			_tear_drop_cooldown = TEAR_DROP_SECONDS
		if manager.has("sorrow_abyss"):
			_open_pool(enemy.global_position)
		break
	if upgraded:
		_charge = 0
		_refresh_charge_bar()
		_play_tear_burst_fx(ctx.get("position", manager.player.global_position), radius)
		# 泪爆额外把环里的敌人再补一刀，让它的"爆发感"落到伤害上。
		for enemy: Node3D in hit_list:
			manager.apply_damage(enemy, float(ctx.get("dealt", 0.0)) * ratio * 0.5,
				{"tag": &"sorrow_tear_burst", "proc_depth": 2})
		# 11 裂潮：满层爆发落地时，再炸一圈 45 伤的水爆。
		if manager.has("sorrow_shards"):
			var blast_at: Vector3 = ctx.get("position", manager.player.global_position)
			manager.aoe(blast_at, parameter("sorrow_shards", "radius", 3.0),
				parameter("sorrow_shards", "damage", 45.0),
				{"tag": &"sorrow_tear_blast", "proc_depth": 2})
			for enemy: Node3D in manager.targets_in_radius(blast_at,
					parameter("sorrow_shards", "radius", 3.0)):
				add_erosion(enemy, 2, {"proc_depth": 1, "tag": &"sorrow_tear_blast"})


## 04 泪海：开一片 20 秒的水潭，泡在里面的敌人每 0.5 秒 +1 层溶蚀。
func _open_pool(point: Vector3) -> void:
	var seconds := parameter("sorrow_abyss", "pool_seconds", 20.0)
	var pool_radius := parameter("sorrow_abyss", "pool_radius", 2.5)
	var pool_cap := int(parameter("sorrow_abyss", "pool_cap", 6.0))
	while _pools.size() >= pool_cap and not _pools.is_empty():
		var old: Dictionary = _pools.pop_front()
		var old_visual = old.get("visual")
		if is_instance_valid(old_visual):
			(old_visual as Node).queue_free()
	_pools.append({
		"center": point,
		"radius": pool_radius,
		"remaining": seconds,
		"tick": 0.0,
		"visual": SorrowWaterFx.pool(manager.player.get_parent(), point, pool_radius, seconds),
	})


func _tick_pools(delta: float) -> void:
	if _pools.is_empty():
		return
	for index in range(_pools.size() - 1, -1, -1):
		var pool_data: Dictionary = _pools[index]
		pool_data.remaining = float(pool_data.remaining) - delta
		if float(pool_data.remaining) <= 0.0:
			_pools.remove_at(index)
			continue
		pool_data.tick = float(pool_data.tick) + delta
		if float(pool_data.tick) < 0.5:
			continue
		pool_data.tick = 0.0
		var centre: Vector3 = pool_data.center
		for enemy: Node3D in manager.targets_in_radius(centre, float(pool_data.radius)):
			add_erosion(enemy, 1, {"proc_depth": 1, "tag": &"sorrow_pool"})


func erosion_layers(enemy: Node) -> int:
	if not is_instance_valid(enemy):
		return 0
	var status = states.get(enemy.get_instance_id())
	return status.layers if is_instance_valid(status) and status.active else 0


func add_erosion(enemy: Node, layers: int, _context: Dictionary = {}) -> void:
	if not _alive(enemy):
		return
	var key := enemy.get_instance_id()
	var status = states.get(key)
	if not is_instance_valid(status) or not status.active:
		status = ErosionStatus.new()
		status.setup(enemy, parameter(GUN, "erosion_duration", 5.0), parameter(GUN, "interval", 0.5))
		enemy.add_child(status)
		states[key] = status
		status.pulse.connect(_pulse)
		status.saturated.connect(func(value: ErosionStatus): spawn_tear(value.target.global_position, 1, {"enemy": value.target, "reason": &"saturation"}))
		status.expired.connect(func(value: ErosionStatus): _remove_state(value.target.get_instance_id()))
	status.add_layers(layers)
	_traits.status_changed(enemy)


func _alive(enemy: Node) -> bool:
	return is_instance_valid(enemy) and manager.is_enemy(enemy) and not manager.health_of(enemy).is_dead()


func _pulse(status: ErosionStatus, layers: int) -> void:
	manager.apply_damage(status.target, parameter(GUN, "damage_per_layer", 4.0) * layers, {"tag": &"sorrow_erosion", "proc_depth": 1})


func _remove_state(key: int) -> void:
	var status = states.get(key)
	if is_instance_valid(status):
		status.cancel()
	states.erase(key)
	if _traits != null and is_instance_valid(status) and is_instance_valid(status.target):
		_traits.status_changed(status.target)


func spawn_tear(pos: Vector3, count := 1, context: Dictionary = {}) -> void:
	var ctx := context.duplicate()
	ctx.merge({"count": count, "position": pos, "reason": &"effect"}, false)
	manager.dispatch(&"sorrow_tear_spawn_before", ctx)
	for index in clampi(int(ctx.count), 0, 32):
		var tear := (load("res://objects/tear_crystal.tscn") as PackedScene).instantiate() as TearCrystal
		manager.player.get_parent().add_child(tear)
		tear.global_position = _tear_ground(pos + Vector3(float(index) * 0.25, 0, 0))
		tears.append(tear)


func _pickup(tear: TearCrystal) -> void:
	if not tear.consume():
		return
	manager.grant_shield(parameter(GUN, "tear_shield", 25.0))
	var origin := manager.player.global_position + Vector3.UP
	manager.dispatch(&"sorrow_tear_collected", {"position": origin})
	_traits.pickup(origin)
	manager.feedback(origin, ErosionStatus.CYAN, 1.0)
	# 06 泪滴：每捡一颗，脚下立刻炸开一圈 4 米水波。
	if manager.has("sorrow_echo") and parameter("sorrow_echo", "splash_on_pickup", 0.0) > 0.0:
		SorrowSplash.burst(manager, {
			"kind": &"tear",
			"target": manager.player,
			"dealt": parameter("sorrow_echo", "splash_damage", 40.0),
			"proc_depth": 0,
		}, parameter("sorrow_echo", "splash_on_pickup", 4.0),
			parameter("sorrow_echo", "splash_ratio", 0.2), &"sorrow_tear_pop")
	# 08 潮汐牵引：每捡一颗，下一发水波 +10%（最多 5 层）。
	if manager.has("sorrow_gravity"):
		_tear_bonus = mini(_tear_bonus + 1, int(parameter("sorrow_gravity", "splash_bonus_cap", 5.0)))
	# 泪晶 = 蓄能：攒满三层，下一发水波变成泪爆。
	_charge = mini(_charge + 1, CHARGE_MAX)
	_refresh_charge_bar()
	if _charge >= CHARGE_MAX:
		manager.feedback(manager.player.global_position + Vector3.UP * 1.2, ErosionStatus.CYAN, 1.6)
		# 蓄满的提示交给枪身上那排格子（全亮 + 呼吸），不再飘字。
	else:
		manager.feedback(origin, ErosionStatus.CYAN, 0.5)



func _clear_front_projectiles(ctx: Dictionary) -> void:
	for shot: Node3D in manager.projectiles():
		if is_instance_valid(shot) and manager.is_enemy(shot.get("source")) and _in_fan(shot.global_position, ctx.position, ctx.direction, parameter(BLADE, "wave_reach", 4.5)):
			manager.feedback(shot.global_position, ErosionStatus.CYAN, 0.15)
			shot.queue_free()
	for enemy: Node3D in manager.enemies():
		if _alive(enemy) and _in_fan(enemy.global_position + Vector3.UP, ctx.position, ctx.direction, manager.blade.strike_reach()):
			add_erosion(enemy, 1)


func _in_fan(point: Vector3, origin: Vector3, direction: Vector3, reach: float) -> bool:
	var offset := point - origin
	if offset.length() > reach or not manager.line_clear(origin, point):
		return false
	offset.y = 0.0
	direction.y = 0.0
	return offset.length_squared() < 0.001 or offset.normalized().dot(direction.normalized()) >= cos(deg_to_rad(40.0))


## 03 冲刺·苍蓝水带：落地那一刻在落点炸一圈水波。
## 水迹（_trace_water / _add_water）已经不再由冲刺产生，只留给 07 的水潭与旧接口。
func _cast_dash_splash(ctx: Dictionary) -> void:
	if not manager.has(DASH):
		return
	var radius := parameter(DASH, "splash_radius", 0.0)
	var ratio := parameter(DASH, "splash_ratio", 0.0)
	if radius <= 0.0 or ratio <= 0.0:
		return
	var landing: Vector3 = ctx.get("position", manager.player.global_position)
	SorrowSplash.burst(manager, {
		"kind": &"dash",
		"origin": landing,
		"position": landing,
		"dealt": parameter(DASH, "splash_damage", 40.0),
		"proc_depth": 0,
	}, radius, ratio, &"sorrow_splash")


func _trace_water(end: Vector3) -> void:
	var gap := _last_dash.distance_to(end)
	if gap < 0.45:
		return
	var pieces := maxi(1, int(ceilf(gap / 0.65)))
	for index in pieces:
		_add_water(_last_dash.lerp(end, float(index + 1) / pieces))
	_last_dash = end


func _add_water(point: Vector3) -> void:
	var radius := parameter(DASH, "radius", 1.15)
	var duration := parameter(DASH, "duration", 3.0)
	waters.append({"center": point, "radius": radius, "remaining": duration})
	_visuals.append(SorrowWaterFx.pool(manager.player.get_parent(), point, radius, duration))


func _tick_water(delta: float) -> void:
	var wet: Dictionary = {}
	var player_wet := false
	for index in range(waters.size() - 1, -1, -1):
		var water: Dictionary = waters[index]
		water.remaining = float(water.remaining) - delta
		if float(water.remaining) <= 0.0:
			waters.remove_at(index)
			continue
		player_wet = player_wet or _inside_water(manager.player, water)
		for enemy: Node3D in manager.enemies():
			if _alive(enemy) and _inside_water(enemy, water):
				wet[enemy.get_instance_id()] = enemy
	for enemy: Node3D in manager.enemies():
		var key := enemy.get_instance_id()
		if wet.has(key):
			manager.set_status(enemy, &"sorrow_water", 0.0, 0.6)
			_wet_time[key] = float(_wet_time.get(key, 0.0)) + delta
			while _wet_time[key] >= 0.5:
				_wet_time[key] -= 0.5
				add_erosion(enemy, 1)
		else:
			manager.clear_status(enemy, &"sorrow_water")
			_wet_time.erase(key)
	if player_wet != _water_boost:
		_water_boost = player_wet
		if player_wet:
			manager.set_modifier(&"sorrow_water", {Stats.MOVE_SPEED: {"mul": 1.3}})
		else:
			manager.remove_modifier(&"sorrow_water")


func _inside_water(actor: Node3D, water: Dictionary) -> bool:
	var offset := actor.global_position - (water.center as Vector3)
	return absf(offset.y) < 0.7 and Vector2(offset.x, offset.z).length() <= float(water.radius) and manager.line_clear(water.center + Vector3.UP * 0.5, actor.global_position + Vector3.UP * 0.5)


func water_regions() -> Array[Dictionary]:
	return waters.duplicate(true)


func cleanup() -> void:
	_traits.cleanup()
	_traits = null
	_prune_transients()
	for key: int in states.keys():
		_remove_state(key)
	for tear: TearCrystal in tears:
		if is_instance_valid(tear):
			tear.queue_free()
	tears.clear()
	for item: Node3D in _visuals:
		if is_instance_valid(item):
			item.queue_free()
	_visuals.clear()
	waters.clear()
	for enemy: Node3D in manager.enemies():
		manager.clear_status(enemy, &"sorrow_water")
	manager.remove_modifier(&"sorrow_water")


func _prune_transients() -> void:
	tears = tears.filter(func(tear): return is_instance_valid(tear) and not tear.consumed)
	_visuals = _visuals.filter(func(item): return is_instance_valid(item))


func _tear_ground(point: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP, point - Vector3.UP * 12.0, CollisionLayers.WORLD)
	var hit := manager.player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and (hit.normal as Vector3).y > 0.5:
		return hit.position + Vector3.UP * 0.28
	return point + Vector3.UP * 0.28
