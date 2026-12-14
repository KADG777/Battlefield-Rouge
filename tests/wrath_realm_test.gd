extends Node3D
var checks := 0
var failed := 0
var player: Player
const ENEMY := preload("res://actors/enemy/wrath/wrath_realm_enemy.tscn")

func _ready() -> void:
	await _run()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(250)
	await get_tree().process_frame
	print("WRATH REALM: %d checks, %d failed" % [checks, failed])
	get_tree().quit(0 if failed == 0 else 1)

func _run() -> void:
	var ground := _wall(Vector3(0, -0.5, 0), Vector3(50, 1, 50))
	player = preload("res://actors/player/player.tscn").instantiate()
	add_child(player)
	player.position = Vector3(0, 0, -6)
	player.stats.set_modifier(&"test_tank_hp", {Stats.MAX_HEALTH: {"add": 9900.0}})
	player.health.health = player.health.max_health
	player.set_process_input(false)
	await _frames(4)
	# 量化参考：打印各变体在 35 伤躯干 / 87.5 伤爆头下的枪数。
	# 这里只做记录，不当作通过条件——血量是设计数值，不是测试约束。
	for kind_id in [0, 1, 2, 3]:
		var probe := _enemy(kind_id, Vector3(0, 0, 30))
		print("  [shots] variant %d body=%d head=%d" % [kind_id,
			ceili(probe.health.max_health / 35.0),
			ceili(probe.health.max_health / (35.0 * 2.5))])
		probe.queue_free()
	await _frames(2)
	var shield := _enemy(1, Vector3.ZERO)
	shield.rotation.y = 0
	shield.health.max_health = 600.0
	shield.health.health = 600.0
	await _frames(2)
	_check("actual shared crystalline body has 24 bones", shield.visual.skeleton.get_bone_count() == 24)
	var original := shield.health.health
	var pressure_start := shield.pressure
	player.stats.set_modifier(&"test_no_crit", {Stats.CRIT_CHANCE: {"add": -1.0}})
	player.weapon._shoot_ray(Vector3(0, 1.1, -6), Vector3.BACK)
	player.stats.remove_modifier(&"test_no_crit")
	_check("real frontal gun ray is blocked", is_equal_approx(shield.health.health, original) and shield.blocked_shots == 1)
	_check("blocked gun pressure is actual requested damage",
		shield.pressure - pressure_start > 35.0 and shield.pressure - pressure_start < 45.0)
	# 盾板只护胸腹：正面打头必须能打进去，但那一枪也会喂它的压力条。
	var before_head := shield.health.health
	var before_pressure := shield.pressure
	shield.health.apply_damage(40.0, Hitbox.BodyPart.HEAD, player,
		{"kind": &"gun", "tag": &"gun", "direction": Vector3.BACK})
	_check("frontal headshot passes through the shield", shield.health.health < before_head)
	_check("head hits also build pressure", shield.pressure > before_pressure)
	_check("head hits are not counted as shield blocks", shield.blocked_shots == 1)
	player.weapon._shoot_ray(Vector3(6, 1.1, 0), Vector3.LEFT)
	_check("real side gun ray penetrates shield", shield.health.health < original)
	var after_side := shield.health.health
	player.weapon._shoot_ray(Vector3(0, 1.1, 6), Vector3.FORWARD)
	_check("real rear gun ray penetrates shield", shield.health.health < after_side)
	var before_blade := shield.health.health
	(shield.get_node("TorsoHitbox") as Hitbox).apply_hit_at(10, player, Vector3(0, 1, -0.3), Vector3.BACK, false, {"kind": &"blade", "direction": Vector3.BACK})
	_check("front melee bypasses bullet-only barrier", shield.health.health < before_blade)
	for i in 3:
		player.weapon._shoot_ray(Vector3(0, 1.1, -6), Vector3.BACK)
	_check("pressure caps at 100", is_equal_approx(shield.pressure, 100.0))
	shield.setup(player, [])
	await _frames(70)
	_check("full pressure starts and releases actual wave", shield.wave_releases == 1 and is_equal_approx(shield.pressure, 0.0))
	var wave: WrathShockwave
	for child in get_children():
		if child is WrathShockwave:
			wave = child
	_check("released wave exists and advances", wave != null and wave.radius > 0)
	shield.queue_free()
	await _frames(3)
	_check("caster death/removal clears pending wave", not is_instance_valid(wave))

	var aggressor := _enemy(2, Vector3(7, 0, 0))
	await _frames(2)
	aggressor.apply_impact(Vector3.RIGHT, 50, 2)
	_check("aggressor rejects ordinary knockback and stagger", aggressor._impact_left == 0 and aggressor._impact_velocity == Vector3.ZERO)
	var previous := aggressor.health.health
	aggressor.health.apply_damage(8, Hitbox.BodyPart.BODY, player)
	_check("armor does not make aggressor immune to HP damage", aggressor.health.health == previous - 8)
	aggressor.setup(player, [])
	aggressor.boon_time_scale = 0.0
	var frozen_pos := aggressor.position
	await _frames(8)
	_check("local Sloth freeze stops Wrath actor movement", aggressor.position.is_equal_approx(frozen_pos))
	aggressor.boon_time_scale = 1.0
	aggressor.queue_free()
	await _frames(2)
	await _test_reader()

	# 蓄压者：即使完全没人打它，压力也会随时间上涨，到 100 自己放波。
	var charger := _enemy(1, Vector3(20, 0, 20))
	charger.setup(player, [])
	await _frames(2)
	var idle_pressure := charger.pressure
	await _frames(45)
	_check("accumulator builds pressure over time without being hit",
		charger.pressure > idle_pressure + 2.0)
	charger.queue_free()
	await _frames(2)

	var wall := _wall(Vector3(0, 2, -5), Vector3(12, 4, 0.4))
	player.position = Vector3(0, 0, -3)
	var piercer := _enemy(0, Vector3(0, 0, 3))
	piercer.setup(player, [])
	await _frames(2)
	_check("piercer commits to visible target with windup", piercer.attack_phase == WrathRealmEnemy.Attack.WINDUP)
	player.position = Vector3(7, 0, -2)
	await _frames(80)
	_check("real WORLD wall contact no longer self-destructs",
		piercer.wall_detonations >= 1 and not piercer.health.is_dead())
	_check("wall contact stacks one frenzy layer", piercer.frenzy >= 1)
	# 挨打也叠层：一次命中 +1，0.45 秒内连击不重复叠。
	var hurt := _enemy(0, Vector3(0, 0, 34))
	hurt.setup(player, [])
	await _frames(2)
	var frenzy_before := hurt.frenzy
	hurt.health.apply_damage(8.0, Hitbox.BodyPart.BODY, player)
	_check("taking a hit stacks one frenzy layer", hurt.frenzy == frenzy_before + 1)
	hurt.health.apply_damage(8.0, Hitbox.BodyPart.BODY, player)
	_check("frenzy gained from damage is throttled", hurt.frenzy == frenzy_before + 1)
	hurt.queue_free()
	await _frames(2)
	_check("wall detonation launches eight actual ricochets", piercer.emitted_shards == 8)
	_check("swept piercer body never crosses wall", piercer.global_position.z > -4.9)
	# 撞墙不再致死：手动打死它，继续验证原有的死亡表现。
	piercer.health.apply_damage(9999, Hitbox.BodyPart.BODY, player)
	await _frames(2)
	_check("death emits all 56 original rigid crystal fragments", piercer.visual.shatter.fragments.size() == 56 and (piercer.visual.shatter.fragments[0].node is RigidBody3D))
	var fragment_material := ((piercer.visual.shatter.fragments[0].node as RigidBody3D).get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	_check("fragments retain crimson instance material", (fragment_material.get_shader_parameter("base_color") as Color).r > 0.3)
	await _frames(125)
	_check("all rigid fragments are reclaimed", not is_instance_valid(piercer.visual.shatter))

	var bullet := WrathRicochet.launch(self, Vector3(0, 1.5, -2), Vector3.FORWARD, player, 4.0, 18.0)
	await _frames(12)
	_check("crystal projectile actually reflects from WORLD", is_instance_valid(bullet) and bullet.bounce_count == 1 and (-bullet.global_basis.z).z > 0.99)
	if is_instance_valid(bullet):
		bullet.queue_free()
	player.position = Vector3(0, 0, -4.0)
	await _frames(2)
	var before_fast_bullet := player.health.health
	WrathRicochet.launch(self, Vector3(0, 1.1, -2), Vector3.FORWARD, piercer, 4.0, 240.0)
	await _frames(2)
	_check("nearer player hitbox wins over wall in same high-speed sweep", player.health.health < before_fast_bullet)
	wall.queue_free()
	piercer.queue_free()
	await _frames(2)

	var caster := _enemy(1, Vector3(0, 0, 0))
	player.position = Vector3(0, 0, 5)
	var before_wave := player.health.health
	var actual_wave := WrathShockwave.new()
	actual_wave.source = caster
	actual_wave.target = player
	add_child(actual_wave)
	await _frames(25)
	_check("expanding wave damages actual player HP", player.health.health < before_wave and actual_wave.hit_player)
	_check("wave pushes the real CharacterBody through shared impulse", player.global_position.z > 5.05)
	var once := player.health.health
	await _frames(20)
	_check("one ring cannot damage twice", player.health.health == once)
	actual_wave.queue_free()
	caster.queue_free()
	await _frames(2)

	# 友方小怪挡在读报者前方时，敌方弹体应穿过友军判定箱命中玩家，不被队友空吞。
	player.position = Vector3(0, 0.04, 12.0)
	player.velocity = Vector3.ZERO
	var blocker := _enemy(WrathRealmEnemy.Variant.AGGRESSOR, Vector3(0, 0.04, 8.0))
	blocker.set_physics_process(false)
	var shooter := _enemy(WrathRealmEnemy.Variant.READER, Vector3(0, 0.04, 2.0))
	shooter.setup(player, [])
	shooter.set_physics_process(false)
	shooter.look_at(player.position, Vector3.UP)
	var hp_before_ally_shot := player.health.health
	shooter._fire_reader_bolt()
	await _frames(28)
	_check("enemy projectile passes through allied hitbox to damage player",
		player.health.health < hp_before_ally_shot)
	blocker.queue_free()
	shooter.queue_free()
	await _frames(2)

	# 激进者对保持横向走位的玩家发起扑击，仍应命中并造成接触伤害。
	var rush_aggressor := _enemy(WrathRealmEnemy.Variant.AGGRESSOR, Vector3(0, 0.04, 3.8))
	rush_aggressor.setup(player, [])
	player.position = Vector3(0, 0.04, 0.0)
	var hp_before_rush := player.health.health
	for tick in 95:
		var t := float(tick) / 60.0
		player.position = Vector3(sin(t * 2.2) * 1.4, 0.04, 0.0)
		await _frames(1)
		if player.health.health < hp_before_rush:
			break
	_check("aggressor rush connects with a strafing player", player.health.health < hp_before_rush)
	rush_aggressor.queue_free()
	await _frames(2)

	var realm := WrathRealm.new()
	add_child(realm)
	await _frames(2)
	_check("white kiln creates ten tilted WORLD walls and eight fissures", realm.walls.size() == 12 and realm.lava.size() == 8)
	_check("eight steam vents and synthesized industrial ambience are active", realm.steam.size() == 8 and realm.ambience.playing)
	realm.set_deprivation(true)
	_check("local loss extinguishes furnace and steam", realm.deprived and realm.steam.all(func(p: CPUParticles3D): return not p.emitting) and not realm.ambience.playing)
	ground.queue_free()

func _test_reader() -> void:
	var reader := _enemy(WrathRealmEnemy.Variant.READER, Vector3.ZERO)
	player.position = Vector3(0, 0.04, -2.9)
	player.velocity = Vector3.ZERO
	reader.setup(player, [])
	await _frames(56)
	_check("an undisturbed reader keeps the paper and walks at patrol speed",
		not reader.paper_torn and is_equal_approx(reader.run_speed, 3.0))
	reader.health.apply_damage(0, Hitbox.BodyPart.BODY, player)
	_check("a zero-damage hit cannot tear the paper", not reader.paper_torn)
	var old_hp := reader.health.health
	player.weapon._shoot_ray(Vector3(0, 1.1, -2.7), Vector3.BACK)
	_check("the first real bullet tears the paper exactly once and starts the ranged form",
		reader.paper_torn and reader.health.health == old_hp
		and is_equal_approx(reader.run_speed, WrathRealmEnemy.READER_COMBAT_SPEED))
	reader.health.apply_damage(5, Hitbox.BodyPart.BODY, player, {"kind": &"blade"})
	_check("even during the tear animation the next melee hit damages the reader", reader.health.health == old_hp - 5)
	var health_before := player.health.health
	var frozen_phase := reader.attack_phase
	reader.boon_time_scale = 0.0
	player.position = reader.position + Vector3(0, 0.04, -10)
	await _frames(10)
	_check("local time stop freezes the reader's attack clock",
		reader.attack_phase == frozen_phase and player.health.health == health_before)
	reader.boon_time_scale = 1.0
	# 等它真正进入前摇，再按前摇长度计时，避免帧数硬编码漂移。
	for i in 90:
		if reader.attack_phase == WrathRealmEnemy.Attack.WINDUP:
			break
		await _frames(1)
	_check("a torn reader winds up at firing range instead of closing in",
		reader.attack_phase == WrathRealmEnemy.Attack.WINDUP)
	var bolts_before := _projectile_count()
	await _frames(32)
	# 弹丸可能在这段时间里已经飞到玩家身上并自我释放，所以同时接受"命中了"。
	_check("the windup ends in a real travelling projectile",
		_projectile_count() > bolts_before or player.health.health < health_before)
	# 玩家站到它头顶也必须能锁到，否则头顶成了无伤安全位。
	reader.attack_phase = WrathRealmEnemy.Attack.APPROACH
	reader.attack_left = 0.0
	player.position = reader.position + Vector3(0, 1.9, -0.6)
	await _frames(2)
	var overhead_phase := reader.attack_phase
	var overhead_shots := _projectile_count()
	await _frames(40)
	print("[reader] overhead phase %d -> %d, bolts %d -> %d" % [
		overhead_phase, reader.attack_phase, overhead_shots, _projectile_count()])
	_check("a reader can still lock a player standing on its head",
		reader.attack_phase != WrathRealmEnemy.Attack.APPROACH or _projectile_count() > overhead_shots)
	# 高台也一样：高度差不设上限，只要视线通就锁。
	reader.attack_phase = WrathRealmEnemy.Attack.APPROACH
	reader.attack_left = 0.0
	player.position = reader.position + Vector3(0, 9.0, -1.5)
	await _frames(2)
	var high_shots := _projectile_count()
	await _frames(50)
	print("[reader] high ledge phase -> %d, bolts %d -> %d" % [
		reader.attack_phase, high_shots, _projectile_count()])
	_check("a reader can also lock a player far above it",
		reader.attack_phase != WrathRealmEnemy.Attack.APPROACH or _projectile_count() > high_shots)
	player.position = reader.position + Vector3(0, 0.04, -10)
	# 撕纸后的射速很快（0.18 秒），32 帧内可能已经进入下一轮前摇。
	_check("firing keeps cycling through windup and recovery",
		reader.attack_phase in [WrathRealmEnemy.Attack.RECOVER, WrathRealmEnemy.Attack.WINDUP])
	reader.attack_phase = WrathRealmEnemy.Attack.APPROACH
	player.position = reader.position + Vector3(0, 0.04, -3.0)
	await _frames(2)
	var crowded := reader.global_position.distance_to(player.global_position)
	await _frames(30)
	_check("a crowded reader holds its ground instead of retreating",
		reader.global_position.distance_to(player.global_position) <= crowded + 0.5)
	# 把 reader 与玩家放到墙的两侧：只看得到彼此才允许开火。
	var mid := (reader.global_position + player.global_position) * 0.5
	reader.global_position = Vector3(mid.x, 0.04, mid.z + 6.0)
	player.position = Vector3(mid.x, 0.04, mid.z - 6.0)
	var wall := _wall(Vector3(mid.x, 1.2, mid.z), Vector3(7, 2.6, 0.35))
	await _frames(3)
	reader.attack_phase = WrathRealmEnemy.Attack.APPROACH
	reader.attack_left = 0.0
	var blocked_before := _projectile_count()
	await _frames(40)
	# 直接验证机制：墙在中间时视线判定必须为假，它就不会进入前摇。
	_check("WORLD cover breaks the reader's firing line",
		not reader._line_clear(player.global_position + Vector3.UP))
	_check("WORLD cover stops the reader from firing",
		_projectile_count() <= blocked_before)
	wall.queue_free()
	await _frames(4)
	reader.queue_free()
	var other := _enemy(WrathRealmEnemy.Variant.READER, Vector3(8, 0, 0))
	other.health.apply_damage(22, Hitbox.BodyPart.HEAD, player, {"kind": &"blade"})
	_check("a first melee hit can also break an intact paper", other.paper_torn and other.health.health == other.health.max_health)
	other.queue_free()
	var exposed := _enemy(WrathRealmEnemy.Variant.READER, Vector3(-8, 0, 0))
	exposed.health.apply_damage(12, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	_check("true damage tears the paper and retains its existing defense bypass",
		exposed.paper_torn and is_equal_approx(exposed.health.health, exposed.health.max_health - 12.0))
	exposed.queue_free()
	await _frames(3)

## 场上真实存在的弹丸数量（读报者的远程射击）。
func _projectile_count() -> int:
	var count := 0
	for node in get_children():
		if node is Projectile:
			count += 1
	return count


func _enemy(kind: int, pos: Vector3) -> WrathRealmEnemy:
	var actor := ENEMY.instantiate() as WrathRealmEnemy
	actor.variant = kind
	actor.position = pos
	add_child(actor)
	return actor

func _wall(pos: Vector3, size_value: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size_value
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.position = pos
	return body

func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
