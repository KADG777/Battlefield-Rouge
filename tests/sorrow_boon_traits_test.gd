extends Node
## 悲伤特质只测新机制：水波（回血 / 铺层 / 半径放大连锁）与泪晶蓄能（减伤 / 伤害加成）。
## 旧的变湿 DOT、伤害延缓、喷泉、打碎泪晶、出手减速都已移除，不再有对应断言。

const GUN := "res://buffs/resources/sorrow/sorrow_gun_needles.tres"

var _player: Player
var _manager: BoonManager
var _effect: SorrowEffect
var _checks := 0
var _failed := 0


class Target extends CharacterBody3D:
	var health: Health
	var boon_time_scale := 1.0


func _ready() -> void:
	await get_tree().process_frame
	await _run()
	print("SORROW TRAITS: %d checks, %d failed" % [_checks, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _run() -> void:
	_player = (load("res://actors/player/player.tscn") as PackedScene).instantiate() as Player
	add_child(_player)
	_player.set_physics_process(false)
	_player.weapon.set_process(false)
	_player.melee.set_process(false)
	_player.dash.set_physics_process(false)
	_manager = _player.boons
	_manager.set_physics_process(false)
	_check("equip the sorrow gun core", _manager.equip(load(GUN) as BoonData))
	_effect = _manager.effect_for(load("res://buffs/effects/sorrow_effect.gd")) as SorrowEffect
	_effect.tear_magnet = false
	var near_a := _target(Vector3(0, 0, -3))
	var near_b := _target(Vector3(1.6, 0, -3))
	var near_c := _target(Vector3(-1.6, 0, -3))   # 水波不打卡源自己，所以至少要三个敌人才算'扫到 2 个'
	for index in 3:
		await get_tree().physics_frame

	# --- 05 潮涌：水波扫到 2 个以上回 10 血
	_check("equip tide surge", _manager.equip(load("res://buffs/resources/sorrow/sorrow_buffer.tres") as BoonData))
	var health := _manager.health_of(_player)
	health.health = 50.0
	_cast_at(near_a)
	await get_tree().physics_frame
	_check("a splash hitting two enemies heals ten", health.health > 50.0,
		"%.1f" % health.health)

	# --- 10 浸透：水波给周围 +2 层溶蚀
	_check("equip soak", _manager.equip(load("res://buffs/resources/sorrow/sorrow_pressure.tres") as BoonData))
	_effect.states.clear()
	_cast_at(near_a)
	await get_tree().physics_frame
	_check("a splash soaks nearby enemies with two layers", _effect.erosion_layers(near_b) >= 2,
		"layers=%d" % _effect.erosion_layers(near_b))

	# --- 07 涨潮：半径放大到 10.4 米，并且命中者变成新的波源
	_check("equip flood", _manager.equip(load("res://buffs/resources/sorrow/sorrow_flood.tres") as BoonData))
	var far_enemy := _target(Vector3(9.0, 0, -3))
	await get_tree().physics_frame
	var far_before: float = far_enemy.health.health
	_cast_at(near_a)
	await get_tree().physics_frame
	_check("the enlarged splash reaches an enemy nine metres away", far_enemy.health.health < far_before,
		"%.1f -> %.1f" % [far_before, far_enemy.health.health])

	# --- 09 悲悯：蓄能减伤
	_check("equip mercy", _manager.equip(load("res://buffs/resources/sorrow/sorrow_mercy.tres") as BoonData))
	_effect._charge = 3
	_effect._traits.tick(0.0)
	_check("full tear charge reduces incoming damage",
		_player.stats.get_value(Stats.DAMAGE_TAKEN) < 1.0,
		"damage_taken=%.3f" % _player.stats.get_value(Stats.DAMAGE_TAKEN))

	# --- 08 潮汐牵引：捡泪晶攒伤害加成
	_check("equip gravity", _manager.equip(load("res://buffs/resources/sorrow/sorrow_gravity.tres") as BoonData))
	var tear := (load("res://objects/tear_crystal.tscn") as PackedScene).instantiate() as TearCrystal
	add_child(tear)
	tear.global_position = _player.global_position + Vector3(0, 0.5, 0)
	_effect.tears.clear()
	_effect.tears.append(tear)
	_effect._pickup(tear)
	_check("picking a tear banks a damage bonus", int(_effect.get("_tear_bonus")) > 0,
		"bonus=%d" % int(_effect.get("_tear_bonus")))


## 统一入口：清掉水波冷却再打，否则同一目标连发会被 0.18 秒的冷却挡住。
func _cast_at(source: Node3D) -> void:
	SorrowSplash._last_fire.clear()
	_effect._cast_splash({"kind": &"gun", "target": source, "dealt": 20.0,
		"position": source.global_position, "proc_depth": 0}, "sorrow_gun_needles")


func _target(point: Vector3) -> Target:
	var actor := Target.new()
	actor.position = point
	actor.health = Health.new()
	actor.health.name = "Health"
	actor.health.team = 1
	actor.health.max_health = 900.0
	actor.add_child(actor.health)
	var hitbox := Hitbox.new()
	hitbox.body_part = Hitbox.BodyPart.BODY
	hitbox.name = "Hitbox"
	actor.add_child(hitbox)
	add_child(actor)
	_manager.register_enemy(actor)
	return actor


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failed += 1
	print("%s %s%s" % ["PASS" if ok else "FAIL", label, "" if detail.is_empty() else "  (" + detail + ")"])
