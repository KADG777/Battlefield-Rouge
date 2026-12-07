class_name RiftManager
extends RefCounted
## Subconscious Rift (Chaos) engine: 8 temporary curses × 8 permanent blessings.
## Owned by BoonManager, serialized through RunDirector snapshots, and reset on new runs.

signal changed
signal curse_accepted(entry: Dictionary)
signal rift_transformed(entry: Dictionary)
signal defiance_triggered(player: Node)

const STATS_SOURCE := &"rift_modifiers"

const TIER_COMMON := 0
const TIER_RARE := 1
const TIER_EPIC := 2
const TIER_LEGENDARY := 3

const TIER_NAMES: Array[String] = ["普通", "稀有", "史诗", "传说"]
const TIER_COLORS: Array[Color] = [
	Color("b99af5"),
	Color("69c2ff"),
	Color("de86ff"),
	Color("f7cb52"),
]

const VOID_STRIDE_DURATION := 1.5
const VOID_STRIDE_DAMAGE_BONUS := 0.25
const LEGENDARY_SLOT_CHANCE := 0.08
const MAX_ACTIVE_CURSES := 16
const MAX_COMPLETED_BLESSINGS := 32

const CURSE_IDS: Array[String] = [
	"weightless_cadence",
	"sluggish_reload",
	"dash_overload",
	"blind_reticle",
	"fragile_shell",
	"heavy_trigger",
	"stagnant_pulse",
	"dust_dissipation",
]

const BLESSING_IDS: Array[String] = [
	"shattered_gun_soul",
	"rift_blade_edge",
	"runaway_pulse",
	"deep_capacity",
	"aftershock_crit",
	"void_stride",
	"abundant_fissure",
	"immortal_echo",
]

const CURSES: Dictionary = {
	"weightless_cadence": {
		"id": "weightless_cadence",
		"name": "失重步频",
		"icon": "🪽",
		"short": "移速 -20%",
		"description": "移动速度降低 20%",
		"move_speed_mul": 0.80,
	},
	"sluggish_reload": {
		"id": "sluggish_reload",
		"name": "迟滞换弹",
		"icon": "↻",
		"short": "换弹耗时 +45%",
		"description": "晶体重组换弹耗时增加 45%",
		"reload_duration_mul": 1.45,
	},
	"dash_overload": {
		"id": "dash_overload",
		"name": "冲刺过载",
		"icon": "⚡",
		"short": "冲刺冷却 +60%",
		"description": "冲刺充能冷却时间增加 60%",
		"dash_cooldown_mul": 1.60,
	},
	"blind_reticle": {
		"id": "blind_reticle",
		"name": "盲目准星",
		"icon": "◉",
		"short": "隐藏血条与预警",
		"description": "隐藏敌方头顶血条与进攻预警圈",
		"hide_warnings": true,
	},
	"fragile_shell": {
		"id": "fragile_shell",
		"name": "易碎心壳",
		"icon": "◈",
		"short": "承伤 +25%",
		"description": "受到的全部战斗伤害提高 25%",
		"damage_taken_mul": 1.25,
	},
	"heavy_trigger": {
		"id": "heavy_trigger",
		"name": "沉重扳机",
		"icon": "⏣",
		"short": "射速 -20%",
		"description": "主武器射击速率降低 20%",
		"fire_rate_mul": 0.80,
	},
	"stagnant_pulse": {
		"id": "stagnant_pulse",
		"name": "滞涩脉冲",
		"icon": "✕",
		"short": "禁用 PULSE (C)",
		"description": "期间锁定 C 键 PULSE 技能不可释放",
		"lock_pulse": true,
	},
	"dust_dissipation": {
		"id": "dust_dissipation",
		"name": "尘埃散逸",
		"icon": "◌",
		"short": "停止获取思绪尘",
		"description": "诅咒持续期间停止获取所有来源的思绪尘",
		"suppress_mind_dust": true,
	},
}

const BLESSINGS: Dictionary = {
	"shattered_gun_soul": {
		"id": "shattered_gun_soul",
		"name": "碎镜枪魂",
		"icon": "✦",
		"kind": "primary_damage",
		"tiers": [0.35, 0.50, 0.65],
		"legendary": false,
		"template": "主武器伤害 +%d%%",
		"short_template": "+%d%%",
		"percent": true,
	},
	"rift_blade_edge": {
		"id": "rift_blade_edge",
		"name": "裂隙刃锋",
		"icon": "⚔",
		"kind": "blade_parry",
		"tiers": [0.55, 0.75, 1.00],
		"legendary": false,
		"template": "近战与弹反伤害 +%d%%",
		"short_template": "+%d%%",
		"percent": true,
	},
	"runaway_pulse": {
		"id": "runaway_pulse",
		"name": "失控脉冲",
		"icon": "◎",
		"kind": "pulse_power",
		"tiers": [0.45, 0.65, 0.85],
		"legendary": false,
		"template": "PULSE（C 键）伤害与范围 +%d%%",
		"short_template": "+%d%%",
		"percent": true,
	},
	"deep_capacity": {
		"id": "deep_capacity",
		"name": "深层扩容",
		"icon": "♥",
		"kind": "max_health",
		"tiers": [35.0, 50.0, 65.0],
		"legendary": false,
		"template": "最大生命 +%d（并等量回复生命）",
		"short_template": "+%d HP",
		"percent": false,
	},
	"aftershock_crit": {
		"id": "aftershock_crit",
		"name": "余波暴击",
		"icon": "✹",
		"kind": "crit_chance",
		"tiers": [0.12, 0.18, 0.24],
		"legendary": false,
		"template": "全来源暴击率 +%d%%",
		"short_template": "+%d%% 暴击",
		"percent": true,
	},
	"void_stride": {
		"id": "void_stride",
		"name": "虚空步履",
		"icon": "»",
		"kind": "void_stride",
		"tiers": [0.25, 0.25, 0.25],
		"legendary": false,
		"template": "额外 +1 冲刺次数，且冲刺后 1.5s 增伤 +%d%%",
		"short_template": "+1 冲刺/+%d%%",
		"percent": true,
	},
	"abundant_fissure": {
		"id": "abundant_fissure",
		"name": "丰饶裂痕",
		"icon": "❖",
		"kind": "economy",
		"tiers": [0.45, 0.65, 0.85],
		"legendary": false,
		"template": "全来源思绪尘与意志碎屑获取 +%d%%",
		"short_template": "+%d%% 产出",
		"percent": true,
	},
	"immortal_echo": {
		"id": "immortal_echo",
		"name": "不灭回响",
		"icon": "♛",
		"kind": "defiance",
		"tiers": [1.0, 1.0, 1.0, 1.0],
		"legendary": true,
		"template": "额外获得 +%d 次局内死亡抗拒（不屈意志）",
		"short_template": "+%d 免死",
		"percent": false,
	},
}

var stats: Stats
var health: Health
var player: Node

var active_rift_curses: Array[Dictionary] = []
var completed_rift_blessings: Array[Dictionary] = []
var extra_defiance_charges := 0
var _post_dash_timer := 0.0
var _next_instance_id := 1
var _cleared_room_keys: Dictionary = {}


func bind(owner_player: Node, owner_stats: Stats, owner_health: Health) -> void:
	player = owner_player
	stats = owner_stats
	health = owner_health
	_ensure_fallback_lethal_guard()
	_apply_stats(false)


func clear(notify := true) -> void:
	active_rift_curses.clear()
	completed_rift_blessings.clear()
	extra_defiance_charges = 0
	_post_dash_timer = 0.0
	_next_instance_id = 1
	_cleared_room_keys.clear()
	if is_instance_valid(stats):
		stats.remove_modifier(STATS_SOURCE)
	if notify:
		changed.emit()


static func curse_spec(curse_id: String) -> Dictionary:
	return CURSES.get(curse_id, {})


static func blessing_spec(blessing_id: String) -> Dictionary:
	return BLESSINGS.get(blessing_id, {})


static func tier_name(tier: int) -> String:
	return TIER_NAMES[clampi(tier, 0, TIER_NAMES.size() - 1)]


static func tier_color(tier: int) -> Color:
	return TIER_COLORS[clampi(tier, 0, TIER_COLORS.size() - 1)]


static func blessing_value(blessing_id: String, tier: int) -> float:
	var spec := blessing_spec(blessing_id)
	if spec.is_empty():
		return 0.0
	var tiers: Array = spec.get("tiers", [0.0])
	if bool(spec.get("legendary", false)):
		return float(tiers[tiers.size() - 1])
	var idx := clampi(tier, TIER_COMMON, mini(TIER_EPIC, tiers.size() - 1))
	return float(tiers[idx])


static func format_blessing_description(blessing_id: String, tier: int) -> String:
	var spec := blessing_spec(blessing_id)
	if spec.is_empty():
		return ""
	var val := blessing_value(blessing_id, tier)
	var num := roundi(val * 100.0) if bool(spec.get("percent", false)) else roundi(val)
	return String(spec.get("template", "%d")) % num


static func format_blessing_short(blessing_id: String, tier: int) -> String:
	var spec := blessing_spec(blessing_id)
	if spec.is_empty():
		return ""
	var val := blessing_value(blessing_id, tier)
	var num := roundi(val * 100.0) if bool(spec.get("percent", false)) else roundi(val)
	return "%s %s" % [String(spec.get("name", blessing_id)), String(spec.get("short_template", "%d")) % num]


static func format_curse_hud_line(entry: Dictionary) -> String:
	var c_id := String(entry.get("curse_id", ""))
	var b_id := String(entry.get("blessing_id", ""))
	var tier := int(entry.get("tier", TIER_COMMON))
	var rooms := maxi(0, int(entry.get("rooms_left", 0)))
	var c_spec := curse_spec(c_id)
	var icon := String(c_spec.get("icon", "⚡"))
	var c_name := String(c_spec.get("name", c_id))
	var b_short := format_blessing_short(b_id, tier)
	return "%s %s · 剩 %d 房 → %s" % [icon, c_name, rooms, b_short]


func roll_offers(rng: RandomNumberGenerator, count := 3, rarity_bonus := 0.0) -> Array[Dictionary]:
	var target_count := clampi(count, 1, mini(CURSE_IDS.size(), BLESSING_IDS.size()))
	var active_curse_set := {}
	for entry in active_rift_curses:
		active_curse_set[String(entry.get("curse_id", ""))] = true

	var preferred_curses: Array[String] = []
	var fallback_curses: Array[String] = []
	for cid in CURSE_IDS:
		if active_curse_set.has(cid):
			fallback_curses.append(cid)
		else:
			preferred_curses.append(cid)
	_shuffle_strings(preferred_curses, rng)
	_shuffle_strings(fallback_curses, rng)
	var curse_pool: Array[String] = []
	curse_pool.append_array(preferred_curses)
	curse_pool.append_array(fallback_curses)

	var normal_blessings: Array[String] = []
	for bid in BLESSING_IDS:
		if not bool(blessing_spec(bid).get("legendary", false)):
			normal_blessings.append(bid)
	_shuffle_strings(normal_blessings, rng)

	var include_legendary := rng.randf() < LEGENDARY_SLOT_CHANCE
	var legendary_slot := rng.randi_range(0, target_count - 1) if include_legendary else -1

	var offers: Array[Dictionary] = []
	var normal_idx := 0
	for i in target_count:
		var cid := curse_pool[i % curse_pool.size()]
		var bid := ""
		var tier := TIER_COMMON
		if i == legendary_slot:
			bid = "immortal_echo"
			tier = TIER_LEGENDARY
		else:
			bid = normal_blessings[normal_idx % normal_blessings.size()]
			normal_idx += 1
			tier = _roll_normal_tier(rng, rarity_bonus)
		var rooms := rng.randi_range(2, 3)
		offers.append({
			"curse_id": cid,
			"rooms_left": rooms,
			"initial_rooms": rooms,
			"blessing_id": bid,
			"tier": tier,
		})
	return offers


func accept_offer(offer: Dictionary) -> Dictionary:
	var cid := String(offer.get("curse_id", ""))
	var bid := String(offer.get("blessing_id", ""))
	if not CURSES.has(cid) or not BLESSINGS.has(bid):
		return {}
	if active_rift_curses.size() >= MAX_ACTIVE_CURSES:
		return {}
	var is_leg := bool(blessing_spec(bid).get("legendary", false))
	var tier := TIER_LEGENDARY if is_leg else clampi(int(offer.get("tier", TIER_COMMON)), TIER_COMMON, TIER_EPIC)
	var rooms := clampi(int(offer.get("rooms_left", 2)), 1, 5)
	var entry := {
		"id": "rift_%d" % _next_instance_id,
		"curse_id": cid,
		"rooms_left": rooms,
		"initial_rooms": maxi(rooms, int(offer.get("initial_rooms", rooms))),
		"blessing_id": bid,
		"tier": tier,
	}
	_next_instance_id += 1
	active_rift_curses.append(entry)
	_apply_stats(false)
	curse_accepted.emit(entry.duplicate(true))
	changed.emit()
	return entry.duplicate(true)


## Grants a completed permanent blessing directly (used for tests or debug helpers).
func grant_completed_blessing(blessing_id: String, tier := TIER_COMMON, curse_id := "") -> Dictionary:
	if not BLESSINGS.has(blessing_id):
		return {}
	var is_leg := bool(blessing_spec(blessing_id).get("legendary", false))
	var resolved_tier := TIER_LEGENDARY if is_leg else clampi(tier, TIER_COMMON, TIER_EPIC)
	var done := {
		"blessing_id": blessing_id,
		"tier": resolved_tier,
		"curse_id": curse_id if CURSES.has(curse_id) else "",
	}
	completed_rift_blessings.append(done)
	if blessing_id == "immortal_echo":
		extra_defiance_charges += 1
		_ensure_fallback_lethal_guard()
	_apply_stats(blessing_id == "deep_capacity")
	rift_transformed.emit(done.duplicate(true))
	changed.emit()
	return done.duplicate(true)


## Decrements active curse timers ONLY on actual combat or miniboss room clears.
## Shop, rest sanctuary, and rift transition rooms never consume countdown.
func on_combat_room_cleared(room_key: String, room_type: String) -> Array[Dictionary]:
	var transformed: Array[Dictionary] = []
	if room_type != "combat" and room_type != "miniboss":
		return transformed
	if not room_key.is_empty():
		if _cleared_room_keys.has(room_key):
			return transformed
		_cleared_room_keys[room_key] = true
	if active_rift_curses.is_empty():
		return transformed

	var remaining: Array[Dictionary] = []
	var gained_max_hp := false
	for entry in active_rift_curses:
		var updated := entry.duplicate(true)
		var left := int(updated.get("rooms_left", 1)) - 1
		if left <= 0:
			var bid := String(updated.get("blessing_id", ""))
			var tier := int(updated.get("tier", TIER_COMMON))
			var done := {
				"blessing_id": bid,
				"tier": tier,
				"curse_id": String(updated.get("curse_id", "")),
			}
			completed_rift_blessings.append(done)
			if bid == "immortal_echo":
				extra_defiance_charges += 1
				_ensure_fallback_lethal_guard()
			if bid == "deep_capacity":
				gained_max_hp = true
			transformed.append(done)
		else:
			updated["rooms_left"] = left
			remaining.append(updated)

	active_rift_curses = remaining
	_apply_stats(gained_max_hp)
	for done in transformed:
		rift_transformed.emit(done.duplicate(true))
	changed.emit()
	return transformed


func has_active_curse(curse_id: String) -> bool:
	for entry in active_rift_curses:
		if String(entry.get("curse_id", "")) == curse_id:
			return true
	return false


func active_curse_count(curse_id: String) -> int:
	var count := 0
	for entry in active_rift_curses:
		if String(entry.get("curse_id", "")) == curse_id:
			count += 1
	return count


func completed_blessing_count(blessing_id: String) -> int:
	var count := 0
	for entry in completed_rift_blessings:
		if String(entry.get("blessing_id", "")) == blessing_id:
			count += 1
	return count


func is_pulse_locked() -> bool:
	return has_active_curse("stagnant_pulse")


func hides_enemy_warnings() -> bool:
	return has_active_curse("blind_reticle")


func suppresses_mind_dust() -> bool:
	return has_active_curse("dust_dissipation")


func mind_dust_multiplier() -> float:
	return 1.0 + _sum_blessing("abundant_fissure")


func will_shards_multiplier() -> float:
	return 1.0 + _sum_blessing("abundant_fissure")


func pulse_damage_multiplier() -> float:
	return 1.0 + _sum_blessing("runaway_pulse")


func pulse_radius_multiplier() -> float:
	return 1.0 + _sum_blessing("runaway_pulse")


func parry_damage_multiplier() -> float:
	return 1.0 + _sum_blessing("rift_blade_edge")


func aftershock_crit_bonus() -> float:
	return _sum_blessing("aftershock_crit")


func is_post_dash_active() -> bool:
	return _post_dash_timer > 0.0 and completed_blessing_count("void_stride") > 0


func post_dash_damage_multiplier() -> float:
	if not is_post_dash_active():
		return 1.0
	return 1.0 + VOID_STRIDE_DAMAGE_BONUS * float(completed_blessing_count("void_stride"))


func consume_extra_defiance() -> bool:
	if extra_defiance_charges <= 0:
		return false
	extra_defiance_charges -= 1
	changed.emit()
	return true


func on_event(event: StringName, context: Dictionary) -> void:
	match event:
		&"dash_started", &"dash_finished":
			if completed_blessing_count("void_stride") > 0:
				_post_dash_timer = VOID_STRIDE_DURATION
		&"parry":
			var mul := parry_damage_multiplier()
			if mul > 1.0:
				context["damage"] = float(context.get("damage", 0.0)) * mul


func tick(delta: float) -> void:
	if _post_dash_timer > 0.0:
		_post_dash_timer = maxf(0.0, _post_dash_timer - delta)


func export_state() -> Dictionary:
	var curses_copy: Array[Dictionary] = []
	for entry in active_rift_curses:
		curses_copy.append(entry.duplicate(true))
	var blessings_copy: Array[Dictionary] = []
	for entry in completed_rift_blessings:
		blessings_copy.append(entry.duplicate(true))
	var cleared_copy: Array[String] = []
	for k in _cleared_room_keys.keys():
		cleared_copy.append(String(k))
	cleared_copy.sort()
	return {
		"active_curses": curses_copy,
		"completed_blessings": blessings_copy,
		"extra_defiance_charges": extra_defiance_charges,
		"next_instance_id": _next_instance_id,
		"cleared_room_keys": cleared_copy,
	}


func import_state(state: Dictionary, heal_max_hp_delta := false) -> void:
	active_rift_curses.clear()
	completed_rift_blessings.clear()
	extra_defiance_charges = 0
	_post_dash_timer = 0.0
	_cleared_room_keys.clear()
	if not state.is_empty():
		var raw_curses: Variant = state.get("active_curses", [])
		if raw_curses is Array:
			for raw in raw_curses:
				if not raw is Dictionary:
					continue
				var cid := String(raw.get("curse_id", ""))
				var bid := String(raw.get("blessing_id", ""))
				if not CURSES.has(cid) or not BLESSINGS.has(bid):
					continue
				var is_leg := bool(blessing_spec(bid).get("legendary", false))
				var tier := TIER_LEGENDARY if is_leg else clampi(int(raw.get("tier", TIER_COMMON)), TIER_COMMON, TIER_EPIC)
				var rooms := clampi(int(raw.get("rooms_left", 1)), 1, 5)
				active_rift_curses.append({
					"id": String(raw.get("id", "rift_%d" % _next_instance_id)),
					"curse_id": cid,
					"rooms_left": rooms,
					"initial_rooms": maxi(rooms, int(raw.get("initial_rooms", rooms))),
					"blessing_id": bid,
					"tier": tier,
				})
		var raw_blessings: Variant = state.get("completed_blessings", [])
		if raw_blessings is Array:
			for raw in raw_blessings:
				if not raw is Dictionary:
					continue
				var bid := String(raw.get("blessing_id", ""))
				if not BLESSINGS.has(bid):
					continue
				var is_leg := bool(blessing_spec(bid).get("legendary", false))
				var tier := TIER_LEGENDARY if is_leg else clampi(int(raw.get("tier", TIER_COMMON)), TIER_COMMON, TIER_EPIC)
				var cid := String(raw.get("curse_id", ""))
				completed_rift_blessings.append({
					"blessing_id": bid,
					"tier": tier,
					"curse_id": cid if CURSES.has(cid) else "",
				})
		extra_defiance_charges = maxi(0, int(state.get("extra_defiance_charges", 0)))
		_next_instance_id = maxi(1, int(state.get("next_instance_id", active_rift_curses.size() + 1)))
		var raw_cleared: Variant = state.get("cleared_room_keys", [])
		if raw_cleared is Array:
			for raw_key in raw_cleared:
				if raw_key is String and not String(raw_key).is_empty():
					_cleared_room_keys[String(raw_key)] = true
	_ensure_fallback_lethal_guard()
	_apply_stats(heal_max_hp_delta)
	changed.emit()


static func is_valid_state(state: Variant) -> bool:
	if not state is Dictionary:
		return false
	var d := state as Dictionary
	var raw_curses: Variant = d.get("active_curses", [])
	if not raw_curses is Array or (raw_curses as Array).size() > MAX_ACTIVE_CURSES:
		return false
	for raw in raw_curses:
		if not raw is Dictionary:
			return false
		var cid := String(raw.get("curse_id", ""))
		var bid := String(raw.get("blessing_id", ""))
		if not CURSES.has(cid) or not BLESSINGS.has(bid):
			return false
		var rooms: Variant = raw.get("rooms_left", -1)
		if not (rooms is int or rooms is float) or int(rooms) < 1 or int(rooms) > 5 or float(rooms) != float(int(rooms)):
			return false
		var tier: Variant = raw.get("tier", -1)
		if not (tier is int or tier is float) or int(tier) < 0 or int(tier) > TIER_LEGENDARY or float(tier) != float(int(tier)):
			return false
	var raw_blessings: Variant = d.get("completed_blessings", [])
	if not raw_blessings is Array or (raw_blessings as Array).size() > MAX_COMPLETED_BLESSINGS:
		return false
	for raw in raw_blessings:
		if not raw is Dictionary:
			return false
		var bid := String(raw.get("blessing_id", ""))
		if not BLESSINGS.has(bid):
			return false
		var tier: Variant = raw.get("tier", -1)
		if not (tier is int or tier is float) or int(tier) < 0 or int(tier) > TIER_LEGENDARY or float(tier) != float(int(tier)):
			return false
		var cid: Variant = raw.get("curse_id", "")
		if not cid is String or (not String(cid).is_empty() and not CURSES.has(String(cid))):
			return false
	var def_charges: Variant = d.get("extra_defiance_charges", 0)
	if not (def_charges is int or def_charges is float) or int(def_charges) < 0 or int(def_charges) > MAX_COMPLETED_BLESSINGS or float(def_charges) != float(int(def_charges)):
		return false
	if d.has("cleared_room_keys"):
		var raw_keys: Variant = d.get("cleared_room_keys")
		if not raw_keys is Array or (raw_keys as Array).size() > 64:
			return false
		for rk in raw_keys:
			if not rk is String or String(rk).is_empty() or String(rk).length() > 32:
				return false
	return true


func _sum_blessing(blessing_id: String) -> float:
	var total := 0.0
	for entry in completed_rift_blessings:
		if String(entry.get("blessing_id", "")) == blessing_id:
			total += blessing_value(blessing_id, int(entry.get("tier", TIER_COMMON)))
	return total


func _apply_stats(heal_max_hp_delta: bool) -> void:
	if not is_instance_valid(stats):
		return
	var mods: Dictionary = {}

	# Active curses (multiplicative stack if duplicates occur).
	var move_mul := 1.0
	var reload_speed_mul := 1.0
	var dash_recharge_mul := 1.0
	var damage_taken_mul := 1.0
	var primary_fire_rate_mul := 1.0
	for entry in active_rift_curses:
		var spec := curse_spec(String(entry.get("curse_id", "")))
		if spec.has("move_speed_mul"):
			move_mul *= float(spec["move_speed_mul"])
		if spec.has("reload_duration_mul"):
			reload_speed_mul *= 1.0 / maxf(0.01, float(spec["reload_duration_mul"]))
		if spec.has("dash_cooldown_mul"):
			dash_recharge_mul *= 1.0 / maxf(0.01, float(spec["dash_cooldown_mul"]))
		if spec.has("damage_taken_mul"):
			damage_taken_mul *= float(spec["damage_taken_mul"])
		if spec.has("fire_rate_mul"):
			primary_fire_rate_mul *= float(spec["fire_rate_mul"])

	if not is_equal_approx(move_mul, 1.0):
		mods[Stats.MOVE_SPEED] = {"mul": move_mul}
	if not is_equal_approx(reload_speed_mul, 1.0):
		mods[Stats.RELOAD_SPEED] = {"mul": reload_speed_mul}
	if not is_equal_approx(dash_recharge_mul, 1.0):
		mods[Stats.DASH_RECHARGE] = {"mul": dash_recharge_mul}
	if not is_equal_approx(damage_taken_mul, 1.0):
		mods[Stats.DAMAGE_TAKEN] = {"mul": damage_taken_mul}
	if not is_equal_approx(primary_fire_rate_mul, 1.0):
		mods[Stats.PRIMARY_FIRE_RATE] = {"mul": primary_fire_rate_mul}

	# Completed permanent blessings.
	var primary_dmg_add := _sum_blessing("shattered_gun_soul")
	if primary_dmg_add > 0.0:
		mods[Stats.PRIMARY_DAMAGE] = {"mul": 1.0 + primary_dmg_add}
	var blade_dmg_add := _sum_blessing("rift_blade_edge")
	if blade_dmg_add > 0.0:
		mods[Stats.MELEE_DAMAGE] = {"mul": 1.0 + blade_dmg_add}
	var max_hp_add := _sum_blessing("deep_capacity")
	if max_hp_add > 0.0:
		mods[Stats.MAX_HEALTH] = {"add": max_hp_add}
	var crit_add := _sum_blessing("aftershock_crit")
	if crit_add > 0.0:
		mods[Stats.CRIT_CHANCE] = {"add": crit_add}
	var dash_charges_add := completed_blessing_count("void_stride")
	if dash_charges_add > 0:
		mods[Stats.DASH_CHARGES] = {"add": float(dash_charges_add)}

	var prev_hp := health.health if is_instance_valid(health) else -1.0
	if mods.is_empty():
		stats.remove_modifier(STATS_SOURCE)
	else:
		stats.set_modifier(STATS_SOURCE, mods)
	if not heal_max_hp_delta and is_instance_valid(health) and prev_hp >= 0.0:
		health.health = clampf(prev_hp, 0.0, health.max_health)


func _ensure_fallback_lethal_guard() -> void:
	if extra_defiance_charges <= 0 or not is_instance_valid(health):
		return
	if not health.lethal_guard.is_valid():
		health.lethal_guard = _standalone_lethal_guard


func _standalone_lethal_guard(_context: Dictionary) -> float:
	if not consume_extra_defiance():
		return 0.0
	defiance_triggered.emit.call_deferred(player)
	return health.max_health * 0.4 if is_instance_valid(health) else 40.0


static func _roll_normal_tier(rng: RandomNumberGenerator, rarity_bonus := 0.0) -> int:
	var roll := rng.randf()
	var bonus := clampf(rarity_bonus, 0.0, 0.50)
	var common_cutoff := clampf(0.55 - bonus, 0.05, 0.55)
	var rare_span := 0.32 + bonus * 0.60
	var rare_cutoff := clampf(common_cutoff + rare_span, common_cutoff, 0.98)
	if roll < common_cutoff:
		return TIER_COMMON
	if roll < rare_cutoff:
		return TIER_RARE
	return TIER_EPIC


static func _shuffle_strings(items: Array[String], rng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := items[i]
		items[i] = items[j]
		items[j] = tmp
