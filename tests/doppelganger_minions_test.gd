extends Node3D
## 终局 Boss 完美替身「领域小怪召唤」验收：
## 主角装备了哪些领域心魔（怠惰/恐惧/暴怒/悲伤），Boss 就依次召唤对应领域的小怪；
## 小怪能注册进战斗、在回廊竞技场里靠导航追击玩家，Boss 死亡/离场时全部清场。

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const BOSS_SCENE := preload("res://actors/boss/flawless_doppelganger/flawless_doppelganger.tscn")
const SLOTH_GUN := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")
const FEAR_BLADE := preload("res://buffs/resources/fear/flash_backstab.tres")
const WRATH_DASH := preload("res://buffs/resources/wrath/wrath_dash_ram.tres")
const SORROW_PULSE := preload("res://buffs/resources/sorrow/sorrow_pulse.tres")

var _checks := 0
var _failures := 0
var player: Player
var boss: FlawlessDoppelganger


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	print("%s %s%s" % ["PASS" if ok else "FAIL", label, "" if detail.is_empty() else " [%s]" % detail])
	if not ok:
		_failures += 1
		push_error("FAIL: %s%s" % [label, "" if detail.is_empty() else " (%s)" % detail])


func _frames(count: int = 2) -> void:
	for _i in count:
		await get_tree().physics_frame


func _build_floor() -> void:
	var body := StaticBody3D.new()
	body.name = "Floor"
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = CollisionLayers.NONE
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(32.0, 0.6, 30.0)
	shape.shape = box
	body.add_child(shape)
	body.position = Vector3(0.0, -0.3, 0.0)
	add_child(body)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(90.0, true).timeout.connect(func() -> void:
		push_error("DOPPELGANGER MINIONS TEST TIMED OUT")
		get_tree().quit(2))
	await get_tree().process_frame
	get_tree().current_scene = null
	await _frames(2)
	_build_floor()
	player = PLAYER_SCENE.instantiate() as Player
	player.position = Vector3(0.0, 0.2, 6.0)
	player.rotation = Vector3.ZERO
	add_child(player)
	player.set_physics_process(false)
	await _frames(1)
	boss = BOSS_SCENE.instantiate() as FlawlessDoppelganger
	add_child(boss)
	boss.setup(player, [])
	player.boons.register_enemy(boss)
	boss.set_combat_active(true)
	boss.set_physics_process(false)
	await _frames(1)

	await _test_reads_equipped_realm_sins()
	await _test_summons_matching_realm_minion()
	await _test_rotation_and_cap()
	await _test_minions_navigate_and_chase()
	await _test_boss_death_clears_minions()

	boss.queue_free()
	player.queue_free()
	await _frames(2)
	print("DOPPELGANGER MINIONS TEST: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_reads_equipped_realm_sins() -> void:
	_check("No equipped realm core means no summon target", boss.equipped_realm_sins().is_empty())
	boss._minion_cooldown = 0.0
	boss._tick_minions(0.1)
	_check("Boss does not summon while the player has no realm core equipped",
		boss.minions_summoned == 0 and boss.living_minions().is_empty())
	var ok := player.boons.equip(SLOTH_GUN) and player.boons.equip(WRATH_DASH)
	_check("Sloth gun + Wrath dash cores equip into the player's slots", ok)
	_check("Boss reads the equipped realm sins in slot order (怠惰, 暴怒)",
		boss.equipped_realm_sins() == [int(BoonData.Sin.SLOTH), int(BoonData.Sin.WRATH)],
		str(boss.equipped_realm_sins()))
	player.boons.traits.clear()
	# 直接清槽，避免后续用例受前面装备影响。
	for slot in player.boons.slots:
		slot.data = null
	await _frames(1)
	_check("Cleared loadout yields no realm sins again", boss.equipped_realm_sins().is_empty())


func _matches_realm_class(minion: Enemy, sin: int) -> bool:
	match sin:
		0: return minion is SlothRealmEnemy
		1: return minion is FearRealmEnemy
		2: return minion is WrathRealmEnemy
		3: return minion is SorrowRealmEnemy
	return false


func _test_summons_matching_realm_minion() -> void:
	var expected := {0: "SlothRealmEnemy", 1: "FearRealmEnemy", 2: "WrathRealmEnemy", 3: "SorrowRealmEnemy"}
	for sin in [0, 1, 2, 3]:
		var minion := boss.summon_realm_minion(sin)
		var variants: Array = FlawlessDoppelganger.MINION_REALM_VARIANTS.get(sin, [])
		_check("Equipped %s sin summons a %s at the arena" % [FlawlessDoppelganger.MINION_REALM_KEYS[sin], expected[sin]],
			minion != null and _matches_realm_class(minion, sin) and minion.target == player
			and player.boons.is_enemy(minion) and variants.has(minion.get("variant")),
			"minion=%s variant=%s" % [str(minion), str(minion.get("variant")) if minion != null else "n/a"])
		await _frames(1)
	boss._clear_minions()
	await _frames(2)
	_check("Clearing minions removes all summoned realm minions", boss.living_minions().is_empty())


func _test_rotation_and_cap() -> void:
	# 主角装备 怠惰 + 恐惧 → Boss 按顺序轮流召唤对应领域小怪。
	player.boons.equip(SLOTH_GUN)
	player.boons.equip(FEAR_BLADE)
	_check("Two-sin loadout reads as [怠惰, 恐惧]",
		boss.equipped_realm_sins() == [int(BoonData.Sin.SLOTH), int(BoonData.Sin.FEAR)],
		str(boss.equipped_realm_sins()))
	boss.minions_summoned = 0
	boss._minion_cursor = 0
	boss._minion_cooldown = 0.0
	boss._realm_summon_counts.clear()
	boss._tick_minions(0.1)
	var first := boss.living_minions()
	_check("First summon follows the first equipped sin (怠惰)",
		first.size() == 1 and first[0] is SlothRealmEnemy and is_equal_approx(boss._minion_cooldown, FlawlessDoppelganger.MINION_SUMMON_INTERVAL),
		"count=%d next_cd=%.2f" % [first.size(), boss._minion_cooldown])
	boss._tick_minions(0.1)
	_check("Summon interval blocks an immediate second summon",
		boss.living_minions().size() == 1 and boss.minions_summoned == 1)
	boss._tick_minions(FlawlessDoppelganger.MINION_SUMMON_INTERVAL)
	var second := boss.living_minions()
	_check("Next summon follows the second equipped sin (恐惧)",
		second.size() == 2 and second[1] is FearRealmEnemy,
		str(second.map(func(m: Node) -> String: return m.name)))
	boss._tick_minions(FlawlessDoppelganger.MINION_SUMMON_INTERVAL)
	boss._tick_minions(FlawlessDoppelganger.MINION_SUMMON_INTERVAL)
	_check("Rotation returns to the first equipped sin and fills the cap",
		boss.living_minions().size() == FlawlessDoppelganger.MAX_MINIONS and boss.living_minions()[2] is SlothRealmEnemy
		and boss.living_minions()[3] is FearRealmEnemy,
		str(boss.living_minions().map(func(m: Node) -> String: return m.name)))
	var sloth_a: Enemy = boss.living_minions()[0]
	var sloth_b: Enemy = boss.living_minions()[2]
	var fear_a: Enemy = boss.living_minions()[1]
	var fear_b: Enemy = boss.living_minions()[3]
	_check("Each realm cycles its own minion variants instead of repeating one type",
		int(sloth_a.get("variant")) != int(sloth_b.get("variant"))
		and int(fear_a.get("variant")) != int(fear_b.get("variant"))
		and int(sloth_a.get("variant")) == int(FlawlessDoppelganger.MINION_REALM_VARIANTS[0][0])
		and int(sloth_b.get("variant")) == int(FlawlessDoppelganger.MINION_REALM_VARIANTS[0][1]),
		"sloth=%s/%s fear=%s/%s" % [str(sloth_a.get("variant")), str(sloth_b.get("variant")),
			str(fear_a.get("variant")), str(fear_b.get("variant"))])
	boss._minion_cooldown = 0.0
	boss._tick_minions(0.1)
	_check("Summon cap stops further minions while four are alive",
		boss.living_minions().size() == FlawlessDoppelganger.MAX_MINIONS
		and is_equal_approx(boss._minion_cooldown, FlawlessDoppelganger.MINION_CAP_RETRY))
	# 空格子出现后（一只阵亡）下一轮继续按轮转补齐到上限。
	var victim := boss.living_minions()[0]
	victim.health.apply_damage(99999.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	await _frames(2)
	boss._tick_minions(FlawlessDoppelganger.MINION_CAP_RETRY)
	_check("After a minion dies the boss refills the cap following the rotation",
		boss.living_minions().size() == FlawlessDoppelganger.MAX_MINIONS and boss.minions_summoned == 5,
		"count=%d total=%d" % [boss.living_minions().size(), boss.minions_summoned])
	boss._clear_minions()
	await _frames(2)


func _test_minions_navigate_and_chase() -> void:
	# 清空后只留暴怒冲刺核心（对应暴怒小怪），验证导航区域让小怪在回廊里真的追人。
	for slot in player.boons.slots:
		slot.data = null
	player.boons.traits.clear()
	player.boons.equip(WRATH_DASH)
	boss.minions_summoned = 0
	boss._minion_cursor = 0
	boss._minion_cooldown = 0.0
	boss._realm_summon_counts.clear()
	var minion := boss.summon_realm_minion(int(BoonData.Sin.WRATH))
	var start_dist := minion.global_position.distance_to(player.global_position) if minion != null else 0.0
	_check("Wrath minion spawns inside the arena on solid ground",
		minion is WrathRealmEnemy and absf(minion.global_position.y) < 0.35
		and start_dist >= FlawlessDoppelganger.MINION_SPAWN_MIN_PLAYER_DISTANCE - 0.05
		and absf(minion.global_position.x) <= FlawlessDoppelganger.MINION_ARENA_HALF_X + 0.1
		and absf(minion.global_position.z) <= FlawlessDoppelganger.MINION_ARENA_HALF_Z + 0.1,
		"pos=%s dist=%.2f" % [str(minion.global_position) if minion != null else "null", start_dist])
	var nav_map := boss.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(nav_map, minion.global_position, player.global_position, true) if minion != null else PackedVector3Array()
	_check("Doppelganger arena exposes a navigation path to the player for minions",
		path.size() >= 2, "points=%d" % path.size())
	await _frames(36)
	var moved := minion.global_position.distance_to(player.global_position) if is_instance_valid(minion) else start_dist
	_check("Summoned realm minion chases the player through the arena navmesh",
		is_instance_valid(minion) and moved < start_dist - 0.35,
		"dist %.2f -> %.2f" % [start_dist, moved])
	boss._clear_minions()
	await _frames(2)


func _test_boss_death_clears_minions() -> void:
	if not player.boons.has(WRATH_DASH.id):
		player.boons.equip(WRATH_DASH)
	boss.minions_summoned = 0
	boss._minion_cursor = 0
	boss._minion_cooldown = 0.0
	boss._realm_summon_counts.clear()
	boss._tick_minions(0.1)
	var alive := boss.living_minions()
	var nav_before := boss._minion_nav_region
	_check("Minion alive before the boss dies", alive.size() == 1 and is_instance_valid(nav_before))
	boss._on_died(null)
	await _frames(3)
	_check("Boss death clears all summoned minions and the helper nav region",
		boss.living_minions().is_empty() and not is_instance_valid(alive[0]) and not is_instance_valid(nav_before),
		"minions=%d nav=%s" % [boss.living_minions().size(), str(is_instance_valid(nav_before))])
	_check("Dead boss refuses further realm summons", boss.summon_realm_minion(int(BoonData.Sin.SLOTH)) == null)
