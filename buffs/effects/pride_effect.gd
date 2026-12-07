class_name PrideEffect
extends BoonEffect
## Runtime implementation and rarity-tier table for the 12 Pride neutral edicts.
## Strictly obeys ARCHITECTURE.md: never touches RunState or RunDirector directly;
## reports economic / max-HP room bounties through BoonManager.pride_reward_granted.

const MOMENTUM_SOURCE := &"pride_momentum_verdict"
const FLOW_SOURCE := &"pride_flow_cadence"
const FLAWLESS_HP_SOURCE := &"pride_flawless_max_hp"

const RARITY_WEIGHTS := {
	BoonData.Rarity.COMMON: 55,
	BoonData.Rarity.RARE: 32,
	BoonData.Rarity.EPIC: 13,
}

## Canonical tier table for Common (0) / Rare (1) / Epic (2) Pride edicts.
const TIER_SPECS := {
	"pride_swift_stride": {
		"tiers": [
			{"stat_modifiers": {"move_speed": {"mul": 1.15}}, "parameters": {}, "desc": "移动速度 +15%。\n步调利落，不拖泥带水。"},
			{"stat_modifiers": {"move_speed": {"mul": 1.22}}, "parameters": {}, "desc": "移动速度 +22%。\n步调利落，不拖泥带水。"},
			{"stat_modifiers": {"move_speed": {"mul": 1.30}}, "parameters": {}, "desc": "移动速度 +30%。\n步调利落，不拖泥带水。"},
		],
		"pom_keys": [],
	},
	"pride_cadence_leap": {
		"tiers": [
			{"stat_modifiers": {"dash_charges": {"add": 1.0}}, "parameters": {"extra_dash_charges": 1}, "desc": "冲刺最大充能 +1。\n多留一拍位移余量。"},
			{"stat_modifiers": {"dash_charges": {"add": 1.0}, "dash_recharge": {"mul": 1.12}}, "parameters": {"extra_dash_charges": 1}, "desc": "冲刺最大充能 +1，冲刺充能速率 +12%。\n多留一拍位移余量。"},
			{"stat_modifiers": {"dash_charges": {"add": 2.0}}, "parameters": {"extra_dash_charges": 2}, "desc": "冲刺最大充能 +2。\n连续腾挪，几乎不留空档。"},
		],
		"pom_keys": [],
	},
	"pride_instant_mag": {
		"tiers": [
			{"stat_modifiers": {"reload_speed": {"mul": 1.35}}, "parameters": {}, "desc": "换弹速度 +35%。\n把换弹停顿压缩到最短。"},
			{"stat_modifiers": {"reload_speed": {"mul": 1.50}}, "parameters": {}, "desc": "换弹速度 +50%。\n把换弹停顿压缩到最短。"},
			{"stat_modifiers": {"reload_speed": {"mul": 1.65}}, "parameters": {}, "desc": "换弹速度 +65%。\n把换弹停顿压缩到最短。"},
		],
		"pom_keys": [],
	},
	"pride_overclock_trigger": {
		"tiers": [
			{"stat_modifiers": {"primary_fire_rate": {"mul": 1.15}}, "parameters": {}, "desc": "主武器射速 +15%。\n更快收束每一次火力输出。"},
			{"stat_modifiers": {"primary_fire_rate": {"mul": 1.22}}, "parameters": {}, "desc": "主武器射速 +22%。\n更快收束每一次火力输出。"},
			{"stat_modifiers": {"primary_fire_rate": {"mul": 1.30}}, "parameters": {}, "desc": "主武器射速 +30%。\n更快收束每一次火力输出。"},
		],
		"pom_keys": [],
	},
	"pride_blade_cyclone": {
		"tiers": [
			{"stat_modifiers": {"melee_speed": {"mul": 1.25}}, "parameters": {}, "desc": "意志短刃挥刀速度 +25%。\n近身出刃与收招更干脆。"},
			{"stat_modifiers": {"melee_speed": {"mul": 1.35}}, "parameters": {}, "desc": "意志短刃挥刀速度 +35%。\n近身出刃与收招更干脆。"},
			{"stat_modifiers": {"melee_speed": {"mul": 1.45}}, "parameters": {}, "desc": "意志短刃挥刀速度 +45%。\n近身出刃与收招更干脆。"},
		],
		"pom_keys": [],
	},
	"pride_hyper_conduit": {
		"tiers": [
			{"stat_modifiers": {"pulse_cooldown_scale": {"mul": 0.78}}, "parameters": {"pulse_cooldown_reduction": 0.22}, "desc": "PULSE（C 键）冷却时间 -22%。\n让核心脉冲更频繁地衔接战局。"},
			{"stat_modifiers": {"pulse_cooldown_scale": {"mul": 0.68}}, "parameters": {"pulse_cooldown_reduction": 0.32}, "desc": "PULSE（C 键）冷却时间 -32%。\n让核心脉冲更频繁地衔接战局。"},
			{"stat_modifiers": {"pulse_cooldown_scale": {"mul": 0.58}}, "parameters": {"pulse_cooldown_reduction": 0.42}, "desc": "PULSE（C 键）冷却时间 -42%。\n让核心脉冲更频繁地衔接战局。"},
		],
		"pom_keys": [],
	},
	"pride_momentum_verdict": {
		"tiers": [
			{"stat_modifiers": {}, "parameters": {"speed_to_damage_ratio": 0.80}, "desc": "额外移动速度的 80% 转化为全伤害加成。\n速度越快，裁决越重。"},
			{"stat_modifiers": {}, "parameters": {"speed_to_damage_ratio": 1.10}, "desc": "额外移动速度的 110% 转化为全伤害加成。\n速度越快，裁决越重。"},
			{"stat_modifiers": {}, "parameters": {"speed_to_damage_ratio": 1.40}, "desc": "额外移动速度的 140% 转化为全伤害加成。\n速度越快，裁决越重。"},
		],
		"pom_keys": ["speed_to_damage_ratio"],
	},
	"pride_flow_cadence": {
		"tiers": [
			{"stat_modifiers": {}, "parameters": {"kill_speed_bonus": 0.20, "recoil_reduction": 0.40, "flow_duration": 3.5}, "desc": "击杀后 3.5 秒内移速 +20%、后坐力 -40%（再次击杀刷新计时）。"},
			{"stat_modifiers": {}, "parameters": {"kill_speed_bonus": 0.26, "recoil_reduction": 0.40, "flow_duration": 3.5}, "desc": "击杀后 3.5 秒内移速 +26%、后坐力 -40%（再次击杀刷新计时）。"},
			{"stat_modifiers": {}, "parameters": {"kill_speed_bonus": 0.32, "recoil_reduction": 0.40, "flow_duration": 3.5}, "desc": "击杀后 3.5 秒内移速 +32%、后坐力 -40%（再次击杀刷新计时）。"},
		],
		"pom_keys": ["kill_speed_bonus"],
	},
	"pride_precision_salvage": {
		"tiers": [
			{"stat_modifiers": {}, "parameters": {"ammo_refill_ratio": 0.40, "graze_radius": 1.8}, "desc": "冲刺极限擦弹或穿越敌弹时，立即回复 40% 弹匣。"},
			{"stat_modifiers": {}, "parameters": {"ammo_refill_ratio": 0.50, "graze_radius": 1.8}, "desc": "冲刺极限擦弹或穿越敌弹时，立即回复 50% 弹匣。"},
			{"stat_modifiers": {}, "parameters": {"ammo_refill_ratio": 0.65, "graze_radius": 1.8}, "desc": "冲刺极限擦弹或穿越敌弹时，立即回复 65% 弹匣。"},
		],
		"pom_keys": ["ammo_refill_ratio"],
	},
	"pride_flawless_bounty": {
		"tiers": [
			{"stat_modifiers": {}, "parameters": {"flawless_dust": 45.0, "flawless_max_health": 10.0}, "desc": "单房无伤清场时，额外获得 +45 思绪尘与 +10 生命上限。"},
			{"stat_modifiers": {}, "parameters": {"flawless_dust": 60.0, "flawless_max_health": 12.0}, "desc": "单房无伤清场时，额外获得 +60 思绪尘与 +12 生命上限。"},
			{"stat_modifiers": {}, "parameters": {"flawless_dust": 75.0, "flawless_max_health": 15.0}, "desc": "单房无伤清场时，额外获得 +75 思绪尘与 +15 生命上限。"},
		],
		"pom_keys": ["flawless_dust", "flawless_max_health"],
	},
	"pride_frugal_ledger": {
		"tiers": [
			{"stat_modifiers": {}, "parameters": {"room_enter_dust": 25.0}, "desc": "每进入一个新房间时，自动获得 +25 思绪尘。"},
			{"stat_modifiers": {}, "parameters": {"room_enter_dust": 35.0}, "desc": "每进入一个新房间时，自动获得 +35 思绪尘。"},
			{"stat_modifiers": {}, "parameters": {"room_enter_dust": 45.0}, "desc": "每进入一个新房间时，自动获得 +45 思绪尘。"},
		],
		"pom_keys": ["room_enter_dust"],
	},
	"pride_efficient_recovery": {
		"tiers": [
			{"stat_modifiers": {}, "parameters": {"rally_ratio": 0.30, "rally_window": 2.0}, "desc": "受击后 2 秒内造成伤害，可夺回损血的 30%（不超过本次损血量）。"},
			{"stat_modifiers": {}, "parameters": {"rally_ratio": 0.40, "rally_window": 2.0}, "desc": "受击后 2 秒内造成伤害，可夺回损血的 40%（不超过本次损血量）。"},
			{"stat_modifiers": {}, "parameters": {"rally_ratio": 0.50, "rally_window": 2.0}, "desc": "受击后 2 秒内造成伤害，可夺回损血的 50%（不超过本次损血量）。"},
		],
		"pom_keys": ["rally_ratio"],
	},
}

var _refreshing_momentum := false
var _last_momentum_mul := 1.0
var _last_dash_physics_frame := -1
var _tracked_projectiles: Dictionary = {}
var _proj_last_pos: Dictionary = {}
var _salvaged_projectiles: Dictionary = {}
var _room_damaged := false
var _room_bounty_claimed := false
var _claimed_flawless_rooms: Dictionary = {}
var _claimed_ledger_rooms: Dictionary = {}
var _local_flawless_hp := 0.0
var _rally_entries: Array[Dictionary] = []


static func roll_rarity(rng: RandomNumberGenerator, rare_epic_bonus: float = 0.0, min_rarity: int = BoonData.Rarity.COMMON) -> int:
	var floor_rarity := clampi(min_rarity, BoonData.Rarity.COMMON, BoonData.Rarity.EPIC)
	if rng == null:
		return floor_rarity
	if floor_rarity >= BoonData.Rarity.EPIC:
		return BoonData.Rarity.EPIC
	if floor_rarity == BoonData.Rarity.RARE:
		var rare_base := float(int(RARITY_WEIGHTS[BoonData.Rarity.RARE]))
		var epic_base := float(int(RARITY_WEIGHTS[BoonData.Rarity.EPIC]))
		var epic_ratio := clampf(epic_base / maxf(rare_base + epic_base, 1.0) + maxf(0.0, rare_epic_bonus) * 0.5, 0.05, 0.90)
		return BoonData.Rarity.EPIC if rng.randf() < epic_ratio else BoonData.Rarity.RARE
	if rare_epic_bonus <= 0.0:
		var total := 0
		for w in RARITY_WEIGHTS.values():
			total += int(w)
		var roll := rng.randi_range(1, total)
		for rarity_key in [BoonData.Rarity.COMMON, BoonData.Rarity.RARE, BoonData.Rarity.EPIC]:
			roll -= int(RARITY_WEIGHTS[rarity_key])
			if roll <= 0:
				return int(rarity_key)
		return BoonData.Rarity.COMMON
	var base_re := float(int(RARITY_WEIGHTS[BoonData.Rarity.RARE]) + int(RARITY_WEIGHTS[BoonData.Rarity.EPIC]))
	var base_total := float(int(RARITY_WEIGHTS[BoonData.Rarity.COMMON])) + base_re
	var target_re := clampf(base_re / base_total + rare_epic_bonus, 0.0, 0.95)
	var common_w := maxi(1, int(round((1.0 - target_re) * 1000.0)))
	var rare_w := maxi(1, int(round(target_re * (float(int(RARITY_WEIGHTS[BoonData.Rarity.RARE])) / base_re) * 1000.0)))
	var epic_w := maxi(1, int(round(target_re * (float(int(RARITY_WEIGHTS[BoonData.Rarity.EPIC])) / base_re) * 1000.0)))
	var weighted := {
		BoonData.Rarity.COMMON: common_w,
		BoonData.Rarity.RARE: rare_w,
		BoonData.Rarity.EPIC: epic_w,
	}
	var sum_w := common_w + rare_w + epic_w
	var roll_w := rng.randi_range(1, sum_w)
	for rarity_key in [BoonData.Rarity.COMMON, BoonData.Rarity.RARE, BoonData.Rarity.EPIC]:
		roll_w -= int(weighted[rarity_key])
		if roll_w <= 0:
			return int(rarity_key)
	return BoonData.Rarity.COMMON


static func with_rarity(base: BoonData, rarity: int) -> BoonData:
	if base == null:
		return null
	var copy := base.duplicate(true) as BoonData
	var tier_idx := clampi(rarity, BoonData.Rarity.COMMON, BoonData.Rarity.EPIC)
	copy.rarity = tier_idx as BoonData.Rarity
	var spec: Dictionary = TIER_SPECS.get(copy.id, {})
	if spec.is_empty():
		return copy
	var tiers: Array = spec.get("tiers", [])
	if tier_idx < tiers.size():
		var tier: Dictionary = tiers[tier_idx]
		copy.stat_modifiers = (tier.get("stat_modifiers", {}) as Dictionary).duplicate(true)
		copy.parameters = (tier.get("parameters", {}) as Dictionary).duplicate(true)
		copy.description = String(tier.get("desc", copy.description))
	var pkeys: Array[String] = []
	for key in spec.get("pom_keys", []):
		pkeys.append(String(key))
	copy.pom_keys = pkeys
	return copy


func setup(owner_manager: BoonManager) -> void:
	super.setup(owner_manager)
	if is_instance_valid(manager):
		if is_instance_valid(manager.stats) and not manager.stats.changed.is_connected(_on_stats_changed):
			manager.stats.changed.connect(_on_stats_changed)
		if is_instance_valid(manager.dash) and not manager.dash.dash_finished.is_connected(_on_dash_finished):
			manager.dash.dash_finished.connect(_on_dash_finished)
		for proj in manager.projectiles():
			_track_projectile(proj)
	_refresh_momentum()


func cleanup() -> void:
	if is_instance_valid(manager):
		if is_instance_valid(manager.stats) and manager.stats.changed.is_connected(_on_stats_changed):
			manager.stats.changed.disconnect(_on_stats_changed)
		if is_instance_valid(manager.dash) and manager.dash.dash_finished.is_connected(_on_dash_finished):
			manager.dash.dash_finished.disconnect(_on_dash_finished)
		manager.remove_modifier(MOMENTUM_SOURCE)
		manager.remove_modifier(FLOW_SOURCE)
		if is_instance_valid(manager.stats):
			manager.stats.remove_modifier(FLAWLESS_HP_SOURCE)
	_last_momentum_mul = 1.0
	_last_dash_physics_frame = -1
	for pid in _tracked_projectiles.keys():
		var ref: WeakRef = _tracked_projectiles[pid]
		var proj := ref.get_ref() as Node3D
		if is_instance_valid(proj):
			var cb := _on_projectile_exiting.bind(proj)
			if proj.tree_exiting.is_connected(cb):
				proj.tree_exiting.disconnect(cb)
	_tracked_projectiles.clear()
	_proj_last_pos.clear()
	_salvaged_projectiles.clear()
	_room_damaged = false
	_room_bounty_claimed = false
	_claimed_flawless_rooms.clear()
	_claimed_ledger_rooms.clear()
	_local_flawless_hp = 0.0
	_rally_entries.clear()
	super.cleanup()


func momentum_damage_multiplier() -> float:
	return _last_momentum_mul


func rally_pool_remaining() -> float:
	var total := 0.0
	for entry in _rally_entries:
		total += float(entry.get("amount", 0.0))
	return total


func rally_time_remaining() -> float:
	var max_left := 0.0
	for entry in _rally_entries:
		max_left = maxf(max_left, float(entry.get("remaining", 0.0)))
	return max_left


func on_event(event: StringName, context: Dictionary) -> void:
	if not is_instance_valid(manager):
		return
	match event:
		&"boon_upgraded", &"boon_equipped", &"boon_removed":
			_refresh_momentum()
		&"enemy_killed":
			_on_enemy_killed()
		&"projectile_registered":
			_track_projectile(context.get("projectile") as Node3D)
		&"dash_started":
			if manager.has("pride_precision_salvage"):
				_tick_precision_salvage(true)
		&"damage_after":
			_on_player_damage(context)
		&"enemy_damage", &"hit_after":
			_on_player_dealt_damage(context)
		&"room_entered":
			_on_room_entered(String(context.get("room_key", "")))
		&"room_cleared":
			_on_room_cleared(String(context.get("room_key", "")))


func tick(delta: float) -> void:
	if not is_instance_valid(manager):
		return
	_refresh_momentum()
	if not _rally_entries.is_empty():
		var active: Array[Dictionary] = []
		for entry in _rally_entries:
			var left := float(entry.get("remaining", 0.0)) - delta
			var amt := float(entry.get("amount", 0.0))
			if left > 0.0 and amt > 0.0001:
				entry["remaining"] = left
				active.append(entry)
		_rally_entries = active
	if manager.has("pride_precision_salvage"):
		_tick_precision_salvage(_is_dash_window_active())


func _on_stats_changed() -> void:
	_refresh_momentum()


func _refresh_momentum() -> void:
	if _refreshing_momentum or not is_instance_valid(manager) or not is_instance_valid(manager.stats):
		return
	if not manager.has("pride_momentum_verdict"):
		if not is_equal_approx(_last_momentum_mul, 1.0):
			_refreshing_momentum = true
			_last_momentum_mul = 1.0
			manager.remove_modifier(MOMENTUM_SOURCE)
			_refreshing_momentum = false
		return
	var base_move := maxf(0.01, float(manager.stats.base.get(Stats.MOVE_SPEED, 1.0)))
	var current_move := manager.stats.get_value(Stats.MOVE_SPEED)
	var extra_speed := maxf(0.0, current_move / base_move - 1.0)
	var ratio := maxf(0.0, manager.scaled_parameter("pride_momentum_verdict", "speed_to_damage_ratio", 0.80))
	var target_mul := snappedf(1.0 + extra_speed * ratio, 0.0001)
	if absf(target_mul - _last_momentum_mul) <= 0.0001:
		return
	_refreshing_momentum = true
	_last_momentum_mul = target_mul
	if target_mul > 1.0001:
		manager.set_modifier(MOMENTUM_SOURCE, {Stats.DAMAGE: {"mul": target_mul}})
	else:
		manager.remove_modifier(MOMENTUM_SOURCE)
	_refreshing_momentum = false


func _on_enemy_killed() -> void:
	var card := manager.get_boon("pride_flow_cadence")
	if card == null:
		return
	var duration := maxf(0.1, float(card.parameters.get("flow_duration", 3.5)))
	var speed_bonus := maxf(0.0, manager.scaled_parameter("pride_flow_cadence", "kill_speed_bonus", 0.20))
	var recoil_red := clampf(float(card.parameters.get("recoil_reduction", 0.40)), 0.0, 0.90)
	manager.set_modifier(FLOW_SOURCE, {
		Stats.MOVE_SPEED: {"mul": 1.0 + speed_bonus},
		Stats.RECOIL_SCALE: {"mul": maxf(0.1, 1.0 - recoil_red)},
	}, duration)


func _on_player_damage(context: Dictionary) -> void:
	var dealt := float(context.get("dealt", 0.0))
	if dealt <= 0.0:
		return
	_room_damaged = true
	var card := manager.get_boon("pride_efficient_recovery")
	if card == null or manager.health == null or manager.health.is_dead():
		return
	var ratio := clampf(manager.scaled_parameter("pride_efficient_recovery", "rally_ratio", 0.30), 0.0, 1.0)
	var window := maxf(0.1, float(card.parameters.get("rally_window", 2.0)))
	var grant := dealt * ratio
	if grant <= 0.0001:
		return
	_rally_entries.append({"amount": grant, "remaining": window})
	var missing := maxf(0.0, manager.health.max_health - manager.health.health)
	var total := rally_pool_remaining()
	var excess := total - missing
	while excess > 0.0001 and not _rally_entries.is_empty():
		var oldest := _rally_entries[0]
		var amt := float(oldest.get("amount", 0.0))
		if amt <= excess + 0.0001:
			excess -= amt
			_rally_entries.remove_at(0)
		else:
			oldest["amount"] = amt - excess
			excess = 0.0


func _on_player_dealt_damage(context: Dictionary) -> void:
	if _rally_entries.is_empty() or not manager.has("pride_efficient_recovery"):
		return
	if manager.health == null or manager.health.is_dead():
		return
	if context.get("source") != manager.player or bool(context.get("_pride_rally_processed", false)):
		return
	var dealt := float(context.get("dealt", 0.0))
	if dealt <= 0.0:
		return
	context["_pride_rally_processed"] = true
	var budget := dealt
	var total_recover := 0.0
	var remaining_entries: Array[Dictionary] = []
	for entry in _rally_entries:
		var amt := float(entry.get("amount", 0.0))
		if budget > 0.0001 and amt > 0.0001:
			var take := minf(amt, budget)
			total_recover += take
			budget -= take
			amt -= take
		if amt > 0.0001:
			entry["amount"] = amt
			remaining_entries.append(entry)
	_rally_entries = remaining_entries
	var healed := manager.health.heal(total_recover) if total_recover > 0.0 else 0.0
	if healed > 0.0:
		manager.pride_reward_granted.emit("pride_efficient_recovery", {"healed": healed})


func _on_room_entered(room_key: String) -> void:
	_room_damaged = false
	_room_bounty_claimed = false
	var card := manager.get_boon("pride_frugal_ledger")
	if card == null:
		return
	if not room_key.is_empty():
		if _claimed_ledger_rooms.has(room_key):
			return
		_claimed_ledger_rooms[room_key] = true
	var dust := maxi(0, int(roundf(manager.scaled_parameter("pride_frugal_ledger", "room_enter_dust", 25.0))))
	if dust > 0:
		manager.pride_reward_granted.emit("pride_frugal_ledger", {
			"mind_dust": dust,
			"room_key": room_key,
		})


func _on_room_cleared(room_key: String) -> void:
	if _room_damaged or not manager.has("pride_flawless_bounty"):
		return
	if not room_key.is_empty():
		if _claimed_flawless_rooms.has(room_key):
			return
		_claimed_flawless_rooms[room_key] = true
	elif _room_bounty_claimed:
		return
	_room_bounty_claimed = true
	var dust := maxi(0, int(roundf(manager.scaled_parameter("pride_flawless_bounty", "flawless_dust", 45.0))))
	var hp_add := maxf(0.0, manager.scaled_parameter("pride_flawless_bounty", "flawless_max_health", 10.0))
	if hp_add > 0.0 and is_instance_valid(manager.stats):
		_local_flawless_hp += hp_add
		manager.stats.set_modifier(FLAWLESS_HP_SOURCE, {Stats.MAX_HEALTH: {"add": _local_flawless_hp}})
	manager.pride_reward_granted.emit("pride_flawless_bounty", {
		"mind_dust": dust,
		"max_health_add": hp_add,
		"room_key": room_key,
	})


func _track_projectile(proj: Node3D) -> void:
	if not is_instance_valid(proj):
		return
	var pid := proj.get_instance_id()
	if not _tracked_projectiles.has(pid):
		_tracked_projectiles[pid] = weakref(proj)
		_proj_last_pos[pid] = proj.global_position
		var cb := _on_projectile_exiting.bind(proj)
		if not proj.tree_exiting.is_connected(cb):
			proj.tree_exiting.connect(cb, CONNECT_ONE_SHOT)


func _on_dash_finished() -> void:
	_last_dash_physics_frame = Engine.get_physics_frames()


func _is_dash_window_active() -> bool:
	if not is_instance_valid(manager) or manager.dash == null:
		return false
	if manager.dash.is_dashing():
		return true
	return _last_dash_physics_frame >= 0 and _last_dash_physics_frame == Engine.get_physics_frames()


func _on_projectile_exiting(proj: Node3D) -> void:
	if not is_instance_valid(proj):
		return
	var pid := proj.get_instance_id()
	if is_instance_valid(manager) and manager.has("pride_precision_salvage"):
		if _is_dash_window_active() and not _salvaged_projectiles.has(pid):
			_evaluate_projectile_salvage(proj, pid)
	_tracked_projectiles.erase(pid)
	_proj_last_pos.erase(pid)
	_salvaged_projectiles.erase(pid)


func _evaluate_projectile_salvage(proj: Node3D, pid: int) -> void:
	if not is_instance_valid(manager) or not is_instance_valid(manager.player) or manager.weapon == null:
		return
	var card := manager.get_boon("pride_precision_salvage")
	if card == null:
		return
	if not manager.is_enemy(proj.get("source")) or bool(proj.get("reflected")):
		return
	var graze_radius := maxf(0.25, float(card.parameters.get("graze_radius", 1.8)))
	var refill_ratio := clampf(manager.scaled_parameter("pride_precision_salvage", "ammo_refill_ratio", 0.40), 0.0, 1.0)
	var player_center := manager.player.global_position + Vector3.UP * 1.0
	var cur_pos := proj.global_position
	var prev_pos: Vector3 = _proj_last_pos.get(pid, cur_pos)
	var closest := Geometry3D.get_closest_point_to_segment(player_center, prev_pos, cur_pos)
	if closest.distance_to(player_center) <= graze_radius:
		_salvaged_projectiles[pid] = true
		var added := manager.weapon.refill_magazine_fraction(refill_ratio)
		if added > 0:
			manager.pride_reward_granted.emit("pride_precision_salvage", {"ammo_refilled": added})


func _tick_precision_salvage(can_trigger: bool) -> void:
	if not is_instance_valid(manager.player) or manager.weapon == null:
		return
	if not manager.has("pride_precision_salvage"):
		return
	for live_proj in manager.projectiles():
		_track_projectile(live_proj)
	for pid in _tracked_projectiles.keys():
		var ref: WeakRef = _tracked_projectiles[pid]
		var proj := ref.get_ref() as Node3D
		if not is_instance_valid(proj):
			_tracked_projectiles.erase(pid)
			_proj_last_pos.erase(pid)
			_salvaged_projectiles.erase(pid)
			continue
		var cur_pos := proj.global_position
		if can_trigger and not _salvaged_projectiles.has(pid):
			_evaluate_projectile_salvage(proj, pid)
		_proj_last_pos[pid] = cur_pos
