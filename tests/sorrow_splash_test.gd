extends Node
## 悲伤「扩散」：命中一个敌人时，它周围的水波要真的伤到旁边的敌人。

const GUN_CARD := "res://buffs/resources/sorrow/sorrow_gun_needles.tres"

var _player: Player
var _manager: BoonManager
var _effect: SorrowEffect
var _checks := 0
var _failed := 0


class Target extends CharacterBody3D:
	var health: Health


func _ready() -> void:
	await get_tree().process_frame
	await _run()
	print("SORROW SPLASH: %d checks, %d failed" % [_checks, _failed])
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
	_check("equip the sorrow gun core", _manager.equip(load(GUN_CARD) as BoonData))
	_effect = _manager.effect_for(load("res://buffs/effects/sorrow_effect.gd")) as SorrowEffect
	var hit_target := _target(Vector3(0, 0, -3))
	var neighbour := _target(Vector3(1.4, 0, -3))
	var far_away := _target(Vector3(0, 0, -12))
	for index in 3:
		await get_tree().physics_frame

	var neighbour_before: float = neighbour.health.health
	var far_before: float = far_away.health.health
	var hit_before: float = hit_target.health.health
	_effect.on_event(&"hit_after", {
		"kind": &"gun",
		"target": hit_target,
		"dealt": 20.0,
		"position": hit_target.global_position,
		"proc_depth": 0,
	})
	await get_tree().physics_frame
	var rings := get_tree().get_root().find_children("*", "MeshInstance3D", true, false) \
		.filter(func(node: Node) -> bool: return String(node.name) == "SorrowSplashRing")
	print("[splash] wave rings in tree: %d" % rings.size())
	_check("the splash spawns a visible water ring", rings.size() > 0)
	var splash: float = hit_before - hit_target.health.health
	_check("the splash does not double-hit the enemy that was struck", is_equal_approx(splash, 0.0))
	_check("a nearby enemy takes splash damage", neighbour.health.health < neighbour_before,
		"%.1f -> %.1f" % [neighbour_before, neighbour.health.health])
	_check("an enemy outside the radius is untouched", is_equal_approx(far_away.health.health, far_before))

	# 冷却：同一目标连续命中不该每次都炸（否则贴脸连发会糊成一片）。
	# 先主动打一发建立记录，紧接着的第二发必须被挡住。
	var ctx := {"target": hit_target, "dealt": 20.0, "proc_depth": 0}
	SorrowSplash.burst(_manager, ctx, 3.0, 0.35, &"sorrow_splash")
	var second_hits := SorrowSplash.burst(_manager, ctx, 3.0, 0.35, &"sorrow_splash").size()
	_check("splash has a short cooldown per target", second_hits == 0)
	# 冷却吃仿真时钟：推进 0.2 秒（> 0.18）之后同一个目标应该还能再炸一次。
	SorrowSplash.advance_clock(0.2)
	var third_hits := SorrowSplash.burst(_manager, ctx, 3.0, 0.35, &"sorrow_splash").size()
	_check("the cooldown releases once the simulated clock advances", third_hits > 0)

	# 连锁层不吃冷却，首层（即使 chain_depth > 0）必须吃冷却。
	var chain_hop := _target(Vector3(3.6, 0, -3))
	var chain_tail := _target(Vector3(6.6, 0, -3))
	await get_tree().physics_frame
	SorrowSplash.advance_clock(0.2)
	SorrowSplash.burst(_manager, {"target": chain_hop, "dealt": 20.0, "proc_depth": 0},
		2.0, 0.35, &"sorrow_splash")
	var tail_before: float = chain_tail.health.health
	var first_chain := SorrowSplash.burst(_manager, ctx, 3.0, 0.35, &"sorrow_splash", 3.5, 2)
	_check("chain layers ignore target cooldown when chaining",
		first_chain.size() > 0 and chain_tail.health.health < tail_before)
	var second_chain := SorrowSplash.burst(_manager, ctx, 3.0, 0.35, &"sorrow_splash", 3.5, 2)
	_check("initial burst still respects cooldown when chain_depth > 0", second_chain.is_empty())

	# 水波自身的伤害不能再次触发水波（proc_depth 挡住递归）。
	var recurse: float = neighbour.health.health
	SorrowSplash.burst(_manager, {
		"target": neighbour,
		"dealt": 50.0,
		"proc_depth": 2,
	}, 3.0, 0.35, &"sorrow_splash")
	await get_tree().physics_frame
	_check("splash damage from a proc cannot chain into another splash",
		is_equal_approx(neighbour.health.health, recurse))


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
