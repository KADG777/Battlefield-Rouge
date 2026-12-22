class_name SorrowEffect
extends BoonEffect
const GUN := "sorrow_gun_needles"
const BLADE := "sorrow_blade_tide"
const DASH := "sorrow_dash_ribbon"
const PULSE := "sorrow_pulse_surge"
const MY_SIN := BoonData.Sin.SORROW
const PULSE_WET := &"sorrow_pulse_wet"
var states: Dictionary = {}
var tears: Array[TearCrystal] = []
var waters: Array[Dictionary] = []
var _pulse_waves: Array[Dictionary] = []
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
	# 跨心魔叠律借用悲伤系其他类型核心时，该卡未必装备在本槽：优先读作者参数。
	if not manager.has(id) and id in [GUN, BLADE, DASH, PULSE]:
		var authored := manager.authored_parameter(id, key, NAN)
		if not is_nan(authored):
			return authored
	var resolved_id := id
	if not manager.has(resolved_id) and id == GUN:
		for core_id: String in [BLADE, DASH, PULSE]:
			if manager.has(core_id):
				resolved_id = core_id
				break
	return manager.scaled_parameter(resolved_id, key, fallback)


## 跨心魔叠律时只响应对应目标心魔系的同型核心（该系有任一核心装备即可）；平时要求本系该型核心已装备。
func _core_active(card_id: String, ctx: Dictionary) -> bool:
	if bool(ctx.get("cross_triggered", false)):
		return int(ctx.get("cross_sin", -1)) == int(MY_SIN) and manager.has_sin_core(int(MY_SIN))
	return manager.has(card_id)


func on_event(event: StringName, ctx: Dictionary) -> void:
	var cross := bool(ctx.get("cross_triggered", false))
	if not cross:
		_traits.on_event(event, ctx)
	_prune_transients()
	match event:
		&"hit_after":
			if int(ctx.get("proc_depth", 0)) > 0 or float(ctx.get("dealt", 0.0)) <= 0.0:
				return
			if ctx.get("kind") == &"gun" and _core_active(GUN, ctx):
				add_erosion(ctx.get("target"), 1, ctx)
				# Start the corrosion streak at the model muzzle; the weapon node
				# itself sits at the camera, which read as "blue from the screen centre".
				var streak_target := _resolve_impact_pos(ctx)
				if manager.player.get_parent() != null and streak_target != Vector3.INF:
					_visuals.append(SorrowWaterFx.streak(manager.player.get_parent(),
						manager.weapon._muzzle_position(manager.weapon.global_position), streak_target))
			# 悲伤扩散：命中就在目标身上溅开一圈水波，环里的其他敌人一起受伤。
			# 不看层数、不看血量，所以集火一只脆皮也能感受到它在往外渗。
			if ctx.get("kind") == &"gun" and _core_active(GUN, ctx):
				_cast_splash(ctx, GUN)
			elif ctx.get("kind") == &"blade" and _core_active(BLADE, ctx):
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
		&"pulse_cast":
			if _core_active(PULSE, ctx):
				ctx["handled"] = true
				ctx["cooldown"] = parameter(PULSE, "cooldown", 7.5)
				ctx["vfx_node"] = _cast_pulse_surge(ctx.get("origin", manager.player.global_position + Vector3.UP), ctx.get("direction", -manager.player.global_basis.z), cross)
		&"pulse_unequipped":
			if String(ctx.get("card_id", "")) == PULSE:
				_clear_pulse()
		&"cross_dash":
			if bool(ctx.get("cross_triggered", false)) and _core_active(DASH, ctx):
				var splash_pos: Vector3 = ctx.get("position", manager.player.global_position)
				_cast_dash_splash({
					"kind": &"dash", "position": splash_pos, "origin": splash_pos,
					"direction": ctx.get("direction", Vector3.FORWARD), "dealt": 0.0, "proc_depth": 0,
				})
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
						spawn_tear(enemy.global_position, 1, {"enemy": enemy, "reason": &"splash_kill" if by_splash else &"death"})
						_tear_drop_cooldown = TEAR_DROP_SECONDS
				if erosion_layers(enemy) > 0:
					_remove_state(enemy.get_instance_id())


func tick(delta: float) -> void:
	# 水波的逐目标冷却与蓄能条呼吸都吃这个仿真时钟，不吃墙钟。
	SorrowSplash.advance_clock(delta)
	_tear_drop_cooldown = maxf(0.0, _tear_drop_cooldown - delta)
	_tick_pulse_waves(delta)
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
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.metallic = 0.62
		mat.roughness = 0.24
		mat.albedo_color = CHARGE_DIM
		mat.emission_enabled = true
		mat.emission = Color(CHARGE_DIM.r, CHARGE_DIM.g, CHARGE_DIM.b)
		mat.emission_energy_multiplier = 0.25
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
			var lit := index < _charge
			var col := CHARGE_LIT if lit else CHARGE_DIM
			mat.albedo_color = col
			mat.emission = Color(col.r, col.g, col.b)
			mat.emission_energy_multiplier = 2.4 if lit else 0.25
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


func _resolve_impact_pos(ctx: Dictionary) -> Vector3:
	if ctx.has("position") and ctx.get("position") is Vector3:
		return ctx.get("position") as Vector3
	var target := ctx.get("target") as Node3D
	if is_instance_valid(target):
		return target.global_position + Vector3.UP * 0.9
	if ctx.has("origin") and ctx.get("origin") is Vector3:
		return (ctx.get("origin") as Vector3) + Vector3.UP * 0.9
	return Vector3.INF


## 泪爆的表现：贴地双层锐利扩圈水纹 + 命中点紧凑菲涅尔晶核 + 稀疏冷蓝棱晶水滴。
## 视觉半径与伤害半径解耦，近相机自适应降不透明度与核半径，严禁糊死第一人称准星。
func _play_tear_burst_fx(burst_origin: Vector3, impact_pos: Vector3, gameplay_radius: float) -> void:
	var parent := manager.player.get_parent()
	if parent == null or not parent.is_inside_tree():
		return
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var cam_factor := BoonVfxStyle.camera_proximity_factor(parent, impact_pos)
	var vis_r := clampf(gameplay_radius * 0.38, 2.6, 4.8)

	# 1. Compact Fresnel impact core anchored cleanly at true hit point (no eye-level giant sphere).
	var base_core_r := clampf(0.54 + vis_r * 0.09, 0.64, 0.96)
	var core_r := lerpf(0.38, base_core_r, cam_factor)
	BoonVfxStyle.spawn_volumetric_burst(
		parent,
		impact_pos,
		ErosionStatus.CYAN,
		core_r,
		0.24,
		false,
		lerpf(0.28, 0.68, cam_factor),
		lerpf(0.62, 1.0, cam_factor))

	# 2. Restrained prismatic droplet spray radiating outward from the hit point.
	var droplet_count := 12 if not is_prism else 16
	BoonVfxParticles.spawn_burst(
		parent,
		impact_pos,
		droplet_count,
		0.56,
		vis_r * 0.75,
		vis_r * 1.55,
		1.15,
		2.65,
		10.5,
		lerpf(0.024, 0.042, cam_factor),
		Color(0.84, 0.97, 1.0, lerpf(0.36, 0.66, cam_factor)),
		ErosionStatus.CYAN,
		(1.35 if not is_prism else 1.85) * lerpf(0.72, 1.0, cam_factor),
		impact_pos.x + impact_pos.z + vis_r,
		0.24,
		1.4,
		2.0)

	# 3. Grounded water puddle + two crisp staggered ripples (or compact spatial crystal ring if aerial).
	var ground := SorrowSplash.probe_ground(parent, burst_origin, manager.player.global_position.y)
	if bool(ground.grounded):
		var ground_pos: Vector3 = ground.position
		var ground_normal: Vector3 = ground.normal
		var pool_r := clampf(vis_r * 0.66, 1.6, 3.2)
		SorrowWaterFx.pool(parent, ground_pos, pool_r, 0.78, lerpf(0.42, 0.68, cam_factor), ground_normal)

		var primary_alpha := lerpf(0.40, 0.74, cam_factor)
		SorrowSplash.spawn_ring_at(
			parent, ground_pos, vis_r, 0.48,
			Color(0.12, 0.62, 0.98, 0.88), primary_alpha, true, false, ground_normal, true)

		var echo_r := minf(5.4, vis_r * 1.18)
		var echo_alpha := lerpf(0.30, 0.56, cam_factor)
		var timer := manager.player.get_tree().create_timer(0.075, false)
		timer.timeout.connect(func() -> void:
			if is_instance_valid(parent) and parent.is_inside_tree():
				SorrowSplash.spawn_ring_at(
					parent, ground_pos, echo_r, 0.52,
					Color(0.28, 0.80, 1.0, 0.78), echo_alpha, false, false, ground_normal, true))
	else:
		var aerial_r := clampf(vis_r * 0.40, 1.0, 1.85)
		SorrowSplash.spawn_ring_at(
			parent, impact_pos, aerial_r, 0.42,
			Color(0.22, 0.76, 1.0, 0.84), lerpf(0.36, 0.66, cam_factor), false, false, Vector3.UP, true, true)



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
	var splash_res := SorrowSplash.burst_ex(manager, ctx, radius, ratio, &"sorrow_splash",
		chain_radius, chain_depth, 0.55, [], false, upgraded, upgraded)
	if not bool(splash_res.fired):
		return
	var hit_list: Array[Node3D] = splash_res.hit_list
	var burst_origin: Vector3 = splash_res.origin
	var impact_pos: Vector3 = splash_res.impact
	var effective_radius: float = float(splash_res.effective_radius)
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
		manager.dispatch(&"sorrow_tear_burst", {"position": impact_pos})
		_play_tear_burst_fx(burst_origin, impact_pos, effective_radius)
		# 泪爆额外把环里的敌人再补一刀，让它的"爆发感"落到伤害上。
		for enemy: Node3D in hit_list:
			manager.apply_damage(enemy, float(ctx.get("dealt", 0.0)) * ratio * 0.5,
				{"tag": &"sorrow_tear_burst", "proc_depth": 2})
		# 11 裂潮：满层爆发落地时，再炸一圈 45 伤的水爆（锚定在受击目标中心，绝不回退到玩家脚下）。
		if manager.has("sorrow_shards"):
			var blast_at := burst_origin + Vector3.UP * 0.9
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
	# 蓄满提示交给枪身三格充能条（全亮+呼吸），脚踝处只给克制低位晶闪，绝不在第一人称眼前炸大球。
	var pickup_parent := manager.player.get_parent()
	if pickup_parent != null:
		var shimmer_r := 0.50 if _charge >= CHARGE_MAX else 0.34
		BoonVfxStyle.spawn_volumetric_burst(
			pickup_parent,
			manager.player.global_position + Vector3.UP * 0.26,
			ErosionStatus.CYAN,
			shimmer_r,
			0.22,
			false,
			0.45,
			0.82)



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
	var upgraded := _charge >= CHARGE_MAX
	if upgraded:
		radius *= TEAR_BURST_RADIUS
		ratio *= TEAR_BURST_RATIO
	# Visual-only wet dash trail puddles & mist droplets from dash origin to landing point.
	var parent := manager.player.get_parent()
	if parent != null and _last_dash.distance_to(landing) > 0.6:
		for step_i in 3:
			var frac := float(step_i + 1) / 4.0
			var trail_pt := _last_dash.lerp(landing, frac)
			SorrowWaterFx.pool(parent, trail_pt, lerpf(0.85, 1.45, frac), lerpf(0.55, 0.95, frac))
	var hit_list := SorrowSplash.burst(manager, {
		"kind": &"dash",
		"origin": landing,
		"position": landing,
		"dealt": parameter(DASH, "splash_damage", 40.0),
		"proc_depth": 0,
	}, radius, ratio, &"sorrow_splash")
	if upgraded:
		_charge = 0
		_refresh_charge_bar()
		_play_tear_burst_fx(landing, landing, radius)
		manager.dispatch(&"sorrow_tear_burst", {
			"position": landing,
			"radius": radius,
			"damage": parameter(DASH, "splash_damage", 40.0) * ratio,
			"hit_list": hit_list,
			"proc_depth": 1,
			"tag": &"sorrow_tear_burst",
		})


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
	var result: Array[Dictionary] = waters.duplicate(true)
	for pool_data: Dictionary in _pools:
		result.append({
			"center": pool_data.center,
			"radius": pool_data.radius,
			"remaining": pool_data.remaining,
		})
	return result


func cleanup() -> void:
	_clear_pulse()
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


func _cast_pulse_surge(origin: Vector3, direction: Vector3, cross := false) -> Node3D:
	var flat_dir := Vector3(direction.x, 0.0, direction.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = -manager.player.global_basis.z
		flat_dir.y = 0.0
	flat_dir = flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var max_range := parameter(PULSE, "range", 7.0)
	var half_angle_deg := parameter(PULSE, "half_angle_deg", 55.0)
	var half_angle_rad := deg_to_rad(half_angle_deg)
	var vfx_origin := Vector3(manager.player.global_position.x, manager.player.global_position.y + 0.18, manager.player.global_position.z)
	var fan_origin := Vector3(manager.player.global_position.x, origin.y, manager.player.global_position.z)
	var vfx := _build_pulse_surge_vfx(vfx_origin, flat_dir, half_angle_rad)
	var wave := {
		"origin": fan_origin,
		"direction": flat_dir,
		"max_range": max_range,
		"half_angle_cos": cos(half_angle_rad),
		"damage": parameter(PULSE, "damage", 40.0),
		"erosion_stacks": int(parameter(PULSE, "erosion_stacks", 2.0)),
		"wet_duration": parameter(PULSE, "wet_duration", 4.0),
		"wet_move_scale": parameter(PULSE, "wet_move_scale", 0.65),
		"elapsed": 0.0,
		"duration": 0.45,
		"hit_enemies": {},
		"node": vfx.node,
		"material": vfx.material,
		"crest_material": vfx.crest_material,
		"cross": cross,
	}
	_pulse_waves.append(wave)
	_apply_pulse_surge_sweep(wave, max_range)
	return vfx.node


func _in_pulse_fan(point: Vector3, origin: Vector3, flat_dir: Vector3, reach: float, half_angle_cos: float) -> bool:
	var offset := point - origin
	if absf(offset.y) > 3.5:
		return false
	var horiz := Vector3(offset.x, 0.0, offset.z)
	var dist := horiz.length()
	if dist > reach:
		return false
	if dist > 0.001 and (horiz / dist).dot(flat_dir) < half_angle_cos:
		return false
	return dist <= 1.1 or manager.line_clear(origin, point)


func _apply_pulse_surge_sweep(wave: Dictionary, reach: float) -> void:
	var origin: Vector3 = wave.origin
	var flat_dir: Vector3 = wave.direction
	var half_cos: float = float(wave.half_angle_cos)
	for shot: Node3D in manager.projectiles():
		if not is_instance_valid(shot):
			continue
		if not manager.is_enemy(shot.get("source")):
			continue
		if shot.has_meta("unblockable") and bool(shot.get_meta("unblockable")):
			continue
		if _in_pulse_fan(shot.global_position, origin, flat_dir, reach, half_cos):
			manager.feedback(shot.global_position, ErosionStatus.CYAN, 0.22)
			shot.queue_free()
	var hit_enemies: Dictionary = wave.hit_enemies
	for enemy: Node3D in manager.enemies():
		if not _alive(enemy):
			continue
		var key := enemy.get_instance_id()
		if hit_enemies.has(key):
			continue
		var target_pos := enemy.global_position + Vector3.UP
		if not _in_pulse_fan(target_pos, origin, flat_dir, reach, half_cos):
			continue
		hit_enemies[key] = true
		manager.set_status(enemy, PULSE_WET, float(wave.wet_duration), float(wave.wet_move_scale))
		add_erosion(enemy, int(wave.erosion_stacks), {"kind": &"pulse", "tag": &"sorrow_pulse"})
		manager.apply_damage(enemy, float(wave.damage), {
			"kind": &"pulse",
			"tag": &"sorrow_pulse",
			"position": target_pos,
			"direction": flat_dir,
			"proc_depth": 0,
			"cross_triggered": bool(wave.get("cross", false)),
		})
		manager.feedback(target_pos, ErosionStatus.CYAN, 0.65)
		if _charge >= CHARGE_MAX:
			_charge = 0
			_refresh_charge_bar()
			var burst_radius := float(wave.get("max_range", 7.0))
			_play_tear_burst_fx(enemy.global_position, target_pos, burst_radius)
			manager.dispatch(&"sorrow_tear_burst", {
				"position": enemy.global_position,
				"radius": burst_radius,
				"damage": float(wave.damage),
				"hit_list": [enemy],
				"proc_depth": 1,
				"tag": &"sorrow_tear_burst",
			})


func _build_pulse_surge_vfx(origin: Vector3, flat_dir: Vector3, half_angle_rad: float) -> Dictionary:
	var is_prism := BoonVfxStyle.preset == BoonVfxStyle.Preset.ETHEREAL_PRISM
	var root := Node3D.new()
	root.name = "SorrowPulseSurge"
	var seed_val := fmod(absf(origin.x * 2.9 + origin.z * 4.7), 20.0)

	# Ground-hugging sweeping fluid sheet with refractive caustics & foam streaks.
	var fan_mesh := MeshInstance3D.new()
	fan_mesh.mesh = BoonVfxStyle.tidal_fan_sheet_mesh(half_angle_rad, 0.16, 1.0, 32)
	var mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_CREST, {
		"progress": 0.0,
		"is_fan": 1.0,
		"time_offset": seed_val,
		"deep_color": Color(0.012, 0.10, 0.22, 1.0),
		"mid_color": ErosionStatus.CYAN,
		"crest_silver": Color(0.86, 0.97, 1.0, 1.0),
		"curl_strength": 0.08,
		"intensity": 1.15 if not is_prism else 1.32,
	})
	fan_mesh.material_override = mat
	fan_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fan_mesh)

	# 3D arched curling breaking wave crest lip at the leading edge of the fan.
	var crest_mesh := MeshInstance3D.new()
	crest_mesh.mesh = BoonVfxStyle.tidal_fan_crest_mesh(half_angle_rad, 1.0, 0.92, 36)
	var crest_mat := BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_CREST, {
		"progress": 0.0,
		"is_fan": 1.0,
		"time_offset": seed_val + 1.9,
		"deep_color": Color(0.015, 0.14, 0.28, 1.0),
		"mid_color": Color(0.18, 0.78, 1.0, 1.0),
		"crest_silver": Color(0.92, 0.99, 1.0, 1.0),
		"curl_strength": 0.34 if not is_prism else 0.42,
		"intensity": 1.28 if not is_prism else 1.48,
	})
	crest_mesh.material_override = crest_mat
	crest_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(crest_mesh)

	var surge_parent := manager.player.get_parent()
	surge_parent.add_child(root)
	var surge_origin := Vector3(origin.x, BoonVfxStyle.surface_y(surge_parent, origin, 0.045), origin.z)
	root.global_position = surge_origin
	if flat_dir.length_squared() > 0.0001:
		root.look_at(surge_origin + flat_dir, Vector3.UP)
	root.scale = Vector3(1.6, 1.0, 1.6)
	BoonVfxParticles.spawn_burst(
		manager.player.get_parent(), origin + flat_dir * 1.4 + Vector3.UP * 0.3,
		20 if not is_prism else 28, 0.55,
		2.8, 6.2, 1.4, 3.6, 9.8, 0.058,
		Color(0.84, 0.96, 1.0, 0.9), ErosionStatus.CYAN, 2.0 if not is_prism else 3.0,
		seed_val, 0.5, 0.0, 2.2)
	return {"node": root, "material": mat, "crest_material": crest_mat}


func _tick_pulse_waves(delta: float) -> void:
	for index in range(_pulse_waves.size() - 1, -1, -1):
		var wave: Dictionary = _pulse_waves[index]
		wave.elapsed = float(wave.elapsed) + delta
		var t := clampf(float(wave.elapsed) / maxf(float(wave.duration), 0.05), 0.0, 1.0)
		var current_reach := lerpf(1.6, float(wave.max_range), 1.0 - pow(1.0 - t, 2.0))
		_apply_pulse_surge_sweep(wave, current_reach)
		if is_instance_valid(wave.node):
			(wave.node as Node3D).scale = Vector3(current_reach, 0.85 + 0.55 * sin(t * PI), current_reach)
			var mat := wave.material as ShaderMaterial
			if mat != null:
				mat.set_shader_parameter("progress", t)
			var crest_mat := wave.crest_material as ShaderMaterial
			if crest_mat != null:
				crest_mat.set_shader_parameter("progress", t)
		if t >= 1.0:
			if is_instance_valid(wave.node):
				(wave.node as Node3D).queue_free()
			_pulse_waves.remove_at(index)


func _clear_pulse() -> void:
	for wave: Dictionary in _pulse_waves:
		if is_instance_valid(wave.node):
			(wave.node as Node3D).queue_free()
	_pulse_waves.clear()
	for enemy: Node3D in manager.enemies():
		manager.clear_status(enemy, PULSE_WET)
