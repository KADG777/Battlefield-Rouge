class_name RealmPlayerEffects
extends Node
## Injected, source-scoped realm hazards. No global run state is read here.
signal changed
signal lethargy_broken(source: StringName)

var player: Player
var effects: Dictionary = {}
## Samples shallow-water motion at the player's feet. XYZ is velocity, W marks a trap core.
var ground_current: Callable
var move_multiplier := 1.0
var jump_multiplier := 1.0
var dash_distance_multiplier := 1.0
var dash_blocked := false
var invert_controls := false
var lethargy_active := false
var monochrome := 0.0
var warnings_enabled := true
## 反向操作的免疫时间：刚刚被翻转过一次，接下来这段时间里谁也翻不动你。
const PANIC_IMMUNITY_SECONDS := 8.0
var panic_immunity := 0.0
var _last_stats: Dictionary = {}


func _init() -> void:
	process_physics_priority = -20


func bind(value: Player) -> void:
	player = value
	player.health.died.connect(_on_died)


func set_effect(source: StringName, values: Dictionary) -> void:
	var entry := values.duplicate()
	if entry.has("owner") and entry.owner is Node:
		entry.owner = weakref(entry.owner)
	if bool(entry.get("invert_controls", false)) and entry.has("duration"):
		entry["_max_duration"] = maxf(float(entry.duration), 0.001)
		# 被翻转过一次就进入免疫，敌人这段时间也不会再发起。
		panic_immunity = PANIC_IMMUNITY_SECONDS
	if bool(entry.get("lethargy", false)) and entry.has("duration"):
		entry["_max_duration"] = maxf(float(entry.duration), 0.001)
	effects[source] = entry
	_refresh()


## 敌人尝试反转之前先问一句：玩家现在免疫吗？
func can_be_panicked() -> bool:
	return panic_immunity <= 0.0


func has_effect(source: StringName) -> bool:
	return effects.has(source)


func _dominant_panic_entry() -> Dictionary:
	if not invert_controls:
		return {}
	var best_entry: Dictionary = {}
	var best_remaining := -1.0
	for entry: Dictionary in effects.values():
		if not bool(entry.get("invert_controls", false)):
			continue
		if not entry.has("duration"):
			return entry
		var rem := float(entry.duration)
		if rem > best_remaining:
			best_remaining = rem
			best_entry = entry
	return best_entry


func panic_remaining() -> float:
	var entry := _dominant_panic_entry()
	if entry.is_empty():
		return 0.0
	return float(entry.duration) if entry.has("duration") else 1.0


func panic_fraction() -> float:
	var entry := _dominant_panic_entry()
	if entry.is_empty():
		return 0.0
	if not entry.has("duration"):
		return 1.0
	var max_dur := maxf(float(entry.get("_max_duration", entry.duration)), 0.001)
	return clampf(float(entry.duration) / max_dur, 0.0, 1.0)


func _dominant_lethargy_entry() -> Dictionary:
	if not lethargy_active:
		return {}
	var best_entry: Dictionary = {}
	var best_remaining := -1.0
	for entry: Dictionary in effects.values():
		if not bool(entry.get("lethargy", false)):
			continue
		if not entry.has("duration"):
			return entry
		var rem := float(entry.duration)
		if rem > best_remaining:
			best_remaining = rem
			best_entry = entry
	return best_entry


func lethargy_remaining() -> float:
	var entry := _dominant_lethargy_entry()
	if entry.is_empty():
		return 0.0
	return float(entry.duration) if entry.has("duration") else 1.0


func lethargy_fraction() -> float:
	var entry := _dominant_lethargy_entry()
	if entry.is_empty():
		return 0.0
	if not entry.has("duration"):
		return 1.0
	var max_dur := maxf(float(entry.get("_max_duration", entry.duration)), 0.001)
	return clampf(float(entry.duration) / max_dur, 0.0, 1.0)


## Clears any active effect marked `break_on_dash` (such as Sloth's heavy
## lethargy snare) when the player triggers a Shift dash.
func break_dash_effects() -> int:
	var broken_sources: Array[StringName] = []
	var broken_lethargy: Array[StringName] = []
	for source in effects.keys():
		var entry: Dictionary = effects[source]
		if bool(entry.get("break_on_dash", false)):
			broken_sources.append(source)
			if bool(entry.get("lethargy", false)):
				broken_lethargy.append(source)
	if broken_sources.is_empty():
		return 0
	for source in broken_sources:
		effects.erase(source)
	_refresh()
	for source in broken_lethargy:
		lethargy_broken.emit(source)
	return broken_sources.size()


func clear_effect(source: StringName) -> void:
	if effects.erase(source):
		_refresh()


func clear_all() -> void:
	effects.clear()
	# 清场时免疫也要一起清：否则换房/重开后玩家还带着上一场的 8 秒免疫，
	# 新房间里所有凝视者都不会发起反向操作，看起来像技能坏了。
	panic_immunity = 0.0
	_refresh()


func _physics_process(delta: float) -> void:
	panic_immunity = maxf(0.0, panic_immunity - delta)
	var dirty := false
	for source in effects.keys():
		var entry: Dictionary = effects[source]
		var owner_ref: WeakRef = entry.get("owner") as WeakRef
		if owner_ref != null and not is_instance_valid(owner_ref.get_ref()):
			effects.erase(source)
			dirty = true
			continue
		if entry.has("duration"):
			entry.duration = maxf(0.0, float(entry.duration) - delta)
			if entry.duration <= 0.0:
				effects.erase(source)
				dirty = true
	if dirty:
		_refresh()


func _refresh() -> void:
	move_multiplier = 1.0
	jump_multiplier = 1.0
	dash_distance_multiplier = 1.0
	dash_blocked = false
	invert_controls = false
	lethargy_active = false
	monochrome = 0.0
	var reload := 1.0
	var cooldown := 1.0
	for entry: Dictionary in effects.values():
		move_multiplier = minf(move_multiplier, clampf(float(entry.get("move_multiplier", 1.0)), 0.0, 1.0))
		jump_multiplier = minf(jump_multiplier, clampf(float(entry.get("jump_multiplier", 1.0)), 0.0, 1.0))
		dash_distance_multiplier = minf(dash_distance_multiplier, clampf(float(entry.get("dash_distance_multiplier", 1.0)), 0.0, 1.0))
		dash_blocked = dash_blocked or bool(entry.get("dash_blocked", false))
		invert_controls = invert_controls or bool(entry.get("invert_controls", false))
		lethargy_active = lethargy_active or bool(entry.get("lethargy", false))
		monochrome = maxf(monochrome, clampf(float(entry.get("monochrome", 0.0)), 0.0, 1.0))
		reload = minf(reload, clampf(float(entry.get("reload_multiplier", 1.0)), 0.05, 1.0))
		cooldown = maxf(cooldown, clampf(float(entry.get("cooldown_multiplier", 1.0)), 1.0, 10.0))
	if lethargy_active:
		dash_blocked = false
		dash_distance_multiplier = 1.0
	if is_instance_valid(player):
		if effects.is_empty():
			if not _last_stats.is_empty():
				player.stats.remove_modifier(&"realm_fields")
				_last_stats.clear()
		else:
			var modifiers := {
				Stats.RELOAD_SPEED: {"mul": reload}, Stats.DASH_RECHARGE: {"mul": 1.0 / cooldown},
				Stats.SHIELD_COOLDOWN: {"mul": cooldown}, Stats.FIRE_RATE: {"mul": 1.0 / cooldown},
			}
			if modifiers != _last_stats:
				_last_stats = modifiers
				player.stats.set_modifier(&"realm_fields", modifiers)
		if dash_blocked:
			player.cancel_forced_movement()
	changed.emit()


func _on_died(_source: Node) -> void:
	clear_all()


func _exit_tree() -> void:
	if is_instance_valid(player) and is_instance_valid(player.stats):
		player.stats.remove_modifier(&"realm_fields")
