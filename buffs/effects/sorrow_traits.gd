class_name SorrowTraits
extends RefCounted
## 悲伤特质现在只负责一件事：把「水波」和「泪晶蓄能」这两条新机制接起来。
##
## 旧的机制全部移除——变湿 DOT、伤害延缓、杀敌喷泉、打碎泪晶、出手减速、
## 子弹减速、护盾封锁都不再存在。悲伤只有两个动词：炸开水波、捡泪晶充能。
##
## 常量保留下来只是为了让别处的引用还能编译；它们的实际效果已全部搬进
## SorrowEffect（水波入口 _cast_splash / 拾取 _pickup / 击杀 enemy_killed）。

const ECHO := "sorrow_echo"
const TIDE := "sorrow_gravity"
const BUFFER := "sorrow_buffer"
const PRESSURE := "sorrow_pressure"
const SHARDS := "sorrow_shards"
const SUFFOCATION := "sorrow_suffocation"
const FLOOD := "sorrow_flood"
const MERCY := "sorrow_mercy"
const ABYSS := "sorrow_abyss"

var owner: SorrowEffect
var manager: BoonManager
var _mercy_count := -1


func setup(effect: SorrowEffect) -> void:
	owner = effect
	manager = owner.manager


func value(id: String, key: String, fallback: float) -> float:
	return owner.parameter(id, key, fallback)


## 水波与泪晶之外不再监听任何事件。
func on_event(_event: StringName, _ctx: Dictionary) -> void:
	pass


func tick(delta: float) -> void:
	owner._prune_transients()
	if manager == null:
		return
	# 09 悲悯：每层蓄能 −6% 受伤（满 3 层 −18%），护盾同时持续回复。
	if manager.has(MERCY):
		var charged := int(owner.get("_charge"))
		if charged != _mercy_count:
			_mercy_count = charged
			manager.set_modifier(&"sorrow_mercy", {Stats.DAMAGE_TAKEN: {
				"mul": 1.0 - minf(0.18, charged * value(MERCY, "splash_reduction", 0.06))}})
		var capacity := value(MERCY, "shield_cap", 35.0)
		if manager.shield_amount < capacity:
			manager.grant_shield(minf(capacity - manager.shield_amount, delta * value(MERCY, "shield_regen", 2.0)), 0.0, capacity)
	else:
		manager.remove_modifier(&"sorrow_mercy")
		_mercy_count = -1


## 溶蚀层现在只当"受到伤害更高"的载体，不再额外施加状态。
func status_changed(_enemy: Node3D) -> void:
	pass


## 拾取的处理全在 SorrowEffect._pickup 里（炸水波 + 蓄能），这里不重复。
func pickup(_origin: Vector3) -> void:
	pass


## 打碎泪晶不再炸水爆；泪爆（蓄能满层）才是唯一的爆发点。
func break_tear(_tear: TearCrystal, _context: Dictionary) -> bool:
	return false


func cleanup() -> void:
	if manager != null:
		manager.remove_modifier(&"sorrow_mercy")
	_mercy_count = -1
	owner = null
	manager = null
