class_name MetaProgressionStore
extends Node
## Local progression. Rewards arrive from the run controller, never from the UI.
signal changed
signal revived(player: Player)
signal mirror_b_first_flipped(row_id: String, line: String)
signal keepsake_unlocked(keepsake_id: String)
signal keepsake_ranked_up(keepsake_id: String, new_rank: int)
signal keepsake_equipped_changed(keepsake_id: String)
signal anchor_watch_triggered(player: Player, heal_amount: float)
const SAVE_PATH := "user://meta_progression.json"
const VERSION := 2
const LEGACY_VERSION := 1
const ACTIVE_RUN_ROOM_SCHEMA := 3
const VALID_ROOM_TYPES := ["combat","shop","miniboss","rest","boss","rift"]
const VALID_DOOR_ROOM_TYPES := ["combat","shop","miniboss","rest","boss","rift","next_floor","threshold"]
const LEGACY_IDS := ["resolve","reflex","defiance","focus","reroll","first_edge","keepsake_slots"]
const LEGACY_MAX_LEVEL := {"resolve":5,"reflex":3,"defiance":1,"focus":3,"reroll":2,"first_edge":1,"keepsake_slots":2}
const LEGACY_KEEPSAKE_ANCHOR_REFUND := 3
const MIRROR_ROW_IDS: Array[String] = ["r1","r2","r3","r4","r5","r6","r7","r8"]
const MIRROR_ROWS := {
	"r1": {
		"title": "核心输出",
		"en_title": "CORE OUTPUT",
		"a": "first_edge",
		"b": "scar_resonance",
		"pride_b_line": "故意带着伤痕去作战？……很冒险。不过如果痛苦真能换来更高的暴击效率，我会替你算清这笔账。",
	},
	"r2": {
		"title": "生存底盘",
		"en_title": "VITAL FOUNDATION",
		"a": "resolve",
		"b": "breathing_mend",
		"pride_b_line": "不把上限堆满，反而靠战后喘息来修补……听起来像某种克制的妥协。只要能撑到下一道门，我也认可。",
	},
	"r3": {
		"title": "容错机制",
		"en_title": "DEFIANCE MARGIN",
		"a": "defiance",
		"b": "stubborn_ember",
		"pride_b_line": "放弃全局容错，改在每个房间紧握一丝余息……你在逼自己把每场战斗都打得恰到好处。有点意思。",
	},
	"r4": {
		"title": "机动闪避",
		"en_title": "EVASIVE CADENCE",
		"a": "reflex",
		"b": "unbalanced_counter",
		"pride_b_line": "刻意贴着攻击边缘冲刺？我不建议拿失衡当策略——但若那零点八秒能让你反手击穿对手，算你赢。",
	},
	"r5": {
		"title": "构筑乘区",
		"en_title": "AMPLIFIER MATRIX",
		"a": "focus",
		"b": "emotion_confluence",
		"pride_b_line": "不再只信精密校准，转而放大交织的心魔状态……你开始摸清它们的共振规律了。记得别被它们反客为主。",
	},
	"r6": {
		"title": "局内经济",
		"en_title": "RUN ECONOMY",
		"a": "order_ration",
		"b": "renunciation",
		"pride_b_line": "主动舍弃赐福来换取体魄与思绪尘？听上去像是挑食……但懂得拒绝多余选项，确实是高效者的素养。",
	},
	"r7": {
		"title": "稀有权重",
		"en_title": "RARITY WEIGHT",
		"a": "edict_selection",
		"b": "twin_resonance",
		"pride_b_line": "把砝码压在两股心魔交汇的双生共鸣上……很反常规。既然你想看看杂质能熔出什么，我陪你试一次。",
	},
	"r8": {
		"title": "随机掌控",
		"en_title": "FATE AUTHORITY",
		"a": "reroll",
		"b": "reroute_authority",
		"pride_b_line": "不去重塑手里的牌，而是直接改写门后的去向……你越来越习惯自己挑路了。很好，效率归你负责。",
	},
}
const MIRROR_NODES := {
	"first_edge": {
		"row": "r1", "side": "A", "name": "无瑕锋芒", "en_name": "FLAWLESS EDGE",
		"max_rank": 3, "will_costs": [30, 60, 100], "anchor_costs": [0, 0, 0],
	},
	"scar_resonance": {
		"row": "r1", "side": "B", "name": "伤痕共振", "en_name": "SCAR RESONANCE",
		"max_rank": 3, "will_costs": [30, 60, 100], "anchor_costs": [0, 0, 0],
	},
	"resolve": {
		"row": "r2", "side": "A", "name": "坚韧心智", "en_name": "RESOLVE",
		"max_rank": 5, "will_costs": [20, 35, 55, 80, 110], "anchor_costs": [0, 0, 0, 0, 0],
	},
	"breathing_mend": {
		"row": "r2", "side": "B", "name": "呼吸愈合", "en_name": "BREATHING MEND",
		"max_rank": 5, "will_costs": [20, 35, 55, 80, 110], "anchor_costs": [0, 0, 0, 0, 0],
	},
	"defiance": {
		"row": "r3", "side": "A", "name": "不屈意志", "en_name": "DEFIANCE",
		"max_rank": 3, "will_costs": [50, 100, 150], "anchor_costs": [1, 2, 3],
	},
	"stubborn_ember": {
		"row": "r3", "side": "B", "name": "倔强余息", "en_name": "STUBBORN EMBER",
		"max_rank": 1, "will_costs": [100], "anchor_costs": [1],
	},
	"reflex": {
		"row": "r4", "side": "A", "name": "突触反射", "en_name": "SYNAPTIC REFLEX",
		"max_rank": 3, "will_costs": [30, 65, 110], "anchor_costs": [0, 0, 0],
	},
	"unbalanced_counter": {
		"row": "r4", "side": "B", "name": "失衡反击", "en_name": "UNBALANCED COUNTER",
		"max_rank": 3, "will_costs": [30, 65, 110], "anchor_costs": [0, 0, 0],
	},
	"focus": {
		"row": "r5", "side": "A", "name": "专注校准", "en_name": "FOCUS CALIBRATION",
		"max_rank": 3, "will_costs": [35, 70, 120], "anchor_costs": [0, 0, 0],
	},
	"emotion_confluence": {
		"row": "r5", "side": "B", "name": "情绪交融", "en_name": "EMOTION CONFLUENCE",
		"max_rank": 3, "will_costs": [35, 70, 120], "anchor_costs": [0, 0, 0],
	},
	"order_ration": {
		"row": "r6", "side": "A", "name": "秩序配给", "en_name": "ORDER RATION",
		"max_rank": 3, "will_costs": [40, 80, 130], "anchor_costs": [0, 0, 0],
	},
	"renunciation": {
		"row": "r6", "side": "B", "name": "断舍离", "en_name": "RENUNCIATION",
		"max_rank": 3, "will_costs": [40, 80, 130], "anchor_costs": [0, 0, 0],
	},
	"edict_selection": {
		"row": "r7", "side": "A", "name": "律令精选", "en_name": "EDICT SELECTION",
		"max_rank": 3, "will_costs": [50, 100, 160], "anchor_costs": [0, 0, 1],
	},
	"twin_resonance": {
		"row": "r7", "side": "B", "name": "双生共鸣", "en_name": "TWIN RESONANCE",
		"max_rank": 3, "will_costs": [50, 100, 160], "anchor_costs": [0, 0, 1],
	},
	"reroll": {
		"row": "r8", "side": "A", "name": "重构决意", "en_name": "REROLL RESOLVE",
		"max_rank": 3, "will_costs": [45, 95, 160], "anchor_costs": [0, 0, 1],
	},
	"reroute_authority": {
		"row": "r8", "side": "B", "name": "改道权柄", "en_name": "REROUTE AUTHORITY",
		"max_rank": 3, "will_costs": [45, 95, 160], "anchor_costs": [0, 0, 1],
	},
}
const IDS := [
	"first_edge","scar_resonance",
	"resolve","breathing_mend",
	"defiance","stubborn_ember",
	"reflex","unbalanced_counter",
	"focus","emotion_confluence",
	"order_ration","renunciation",
	"edict_selection","twin_resonance",
	"reroll","reroute_authority",
]
const NAMES := {
	"first_edge":"无瑕锋芒","scar_resonance":"伤痕共振",
	"resolve":"坚韧心智","breathing_mend":"呼吸愈合",
	"defiance":"不屈意志","stubborn_ember":"倔强余息",
	"reflex":"突触反射","unbalanced_counter":"失衡反击",
	"focus":"专注校准","emotion_confluence":"情绪交融",
	"order_ration":"秩序配给","renunciation":"断舍离",
	"edict_selection":"律令精选","twin_resonance":"双生共鸣",
	"reroll":"重构决意","reroute_authority":"改道权柄",
}
const MAX_LEVEL := {
	"first_edge":3,"scar_resonance":3,
	"resolve":5,"breathing_mend":5,
	"defiance":3,"stubborn_ember":1,
	"reflex":3,"unbalanced_counter":3,
	"focus":3,"emotion_confluence":3,
	"order_ration":3,"renunciation":3,
	"edict_selection":3,"twin_resonance":3,
	"reroll":3,"reroute_authority":3,
}
const WILL_COST := {"resolve":20,"reflex":30,"defiance":50,"focus":35,"reroll":45,"first_edge":30}
const ANCHOR_COST := {"resolve":0,"reflex":0,"defiance":1,"focus":0,"reroll":0,"first_edge":0}
var override_path := ""
var will_shards := 0
var reality_anchors := 0
var mirror_sides: Dictionary = {}
var mirror_ranks: Dictionary = {}
var pride_mirror_b_seen: Array[String] = []
var last_pride_reaction := ""
var last_migrated_from_version := 0
var last_migration_anchor_refund := 0
var levels: Dictionary = {}
var unlocked_weapons: Array[String] = [WeaponCatalog.DEFAULT_WEAPON_ID]
var equipped_weapon: String = WeaponCatalog.DEFAULT_WEAPON_ID
var weapon_levels: Dictionary = {WeaponCatalog.DEFAULT_WEAPON_ID: WeaponCatalog.MIN_LEVEL}
var unlocked_aspects: Array[String] = []
var equipped_aspects: Dictionary = {}
var aspect_ranks: Dictionary = {}
var unlocked_keepsakes: Array[String] = [KeepsakeCatalog.DEFAULT_KEEPSAKE_ID]
var equipped_keepsake: String = KeepsakeCatalog.DEFAULT_KEEPSAKE_ID
var keepsake_clears: Dictionary = {}
var keepsake_stats: Dictionary = {}
var anchor_watch_used := false
var selected_heat_ranks: Dictionary = {}
var heat_bounties: Dictionary = {}
var settled_runs: Array[String] = []
var load_status := "new"
var last_error := ""
var defiance_used_count := 0
var defiance_consumed := false
var stubborn_ember_used_in_room := false
var _current_room_key := ""
var active_run_id := ""
var _bound_player: WeakRef
var _read_only := false
var history := {"run_count":0,"last_depth":0,"death_cause":""}
var discovered_boons: Array[String] = []
var visited_realms: Array[int] = []
var defeated_realms: Array[int] = []
## Realms whose one-time mechanic card has already been shown. Kept separate
## from visited_realms because entering a realm is not the same as explaining it.
var introduced_realms: Array[int] = []
var reconciled := false
var codex_save_pending := false
var isolated_profile := false
## True once the one-shot opening cinematic has been completed. Older v1 saves
## do not carry it; there any recorded progress implies the opening already ran.
var opening_completed := false
## Room-start snapshot of the unfinished campaign, empty when nothing is pending.
## Only the run composition root writes it, and only at safe room boundaries.
var active_run: Dictionary = {}
var _cleanup_profile := false

func _init() -> void:
	_reset_mirror_defaults()
	_reset_weapon_defaults()
	_reset_keepsake_defaults()
	_reset_edict_defaults()

func _reset_mirror_defaults() -> void:
	mirror_sides = {}
	for row_id in MIRROR_ROW_IDS:
		mirror_sides[row_id] = "A"
	mirror_ranks = {}
	for node_id in MIRROR_NODES:
		mirror_ranks[node_id] = 0
	pride_mirror_b_seen.clear()
	last_pride_reaction = ""
	_sync_legacy_levels()

func _sync_legacy_levels() -> void:
	levels = {}
	for node_id in MIRROR_NODES:
		levels[node_id] = mirror_rank(node_id)

func _reset_weapon_defaults() -> void:
	unlocked_weapons = [WeaponCatalog.DEFAULT_WEAPON_ID]
	equipped_weapon = WeaponCatalog.DEFAULT_WEAPON_ID
	weapon_levels = {WeaponCatalog.DEFAULT_WEAPON_ID: WeaponCatalog.MIN_LEVEL}
	unlocked_aspects = WeaponAspectCatalog.default_unlocked_ids()
	equipped_aspects = WeaponAspectCatalog.default_equipped_map()
	aspect_ranks = {}
	for aspect_id in unlocked_aspects:
		aspect_ranks[aspect_id] = WeaponAspectCatalog.MIN_RANK

func _reset_keepsake_defaults() -> void:
	unlocked_keepsakes = [KeepsakeCatalog.DEFAULT_KEEPSAKE_ID]
	equipped_keepsake = KeepsakeCatalog.DEFAULT_KEEPSAKE_ID
	keepsake_clears = {}
	for id in KeepsakeCatalog.IDS:
		keepsake_clears[id] = 0
	keepsake_stats = _default_keepsake_stats()
	anchor_watch_used = false

func _reset_edict_defaults() -> void:
	selected_heat_ranks = EdictCatalog.default_ranks()
	heat_bounties = {}

func _default_keepsake_stats() -> Dictionary:
	return {
		"realm_encounters": {"0": 0, "1": 0, "2": 0, "3": 0},
		"rift_entries": 0,
		"flawless_clears": 0,
		"deaths": 0,
		"climax_reached": false,
		"dedup_run_id": "",
		"dedup_clear_rooms": [],
		"dedup_encounter_floors": [],
	}

func _ready() -> void:
	# Autoloads initialize before a test's _ready, so isolation must happen here.
	if override_path.is_empty():
		var args := OS.get_cmdline_args()
		var testing := DisplayServer.get_name() == "headless" or Engine.is_editor_hint()
		for arg in args:
			if arg.replace("\\","/").contains("/tests/") or arg.begins_with("--fixture="):
				testing = true
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--meta-test-profile=user://meta_test_"):
				override_path = arg.trim_prefix("--meta-test-profile=")
				isolated_profile = true
		if override_path.is_empty() and testing:
			override_path = "user://meta_test_autoload_%d.json" % OS.get_process_id()
			isolated_profile = true
			_cleanup_profile = true
	load_save()
	if name == "MetaProgression":
		Events.boon_chosen.connect(func(card: Resource): record_discoveries([card]))

func _exit_tree() -> void:
	if _cleanup_profile:
		for suffix in ["",".bak",".tmp"]:
			if FileAccess.file_exists(override_path+suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(override_path+suffix))

func record_history(count: int,depth: int,cause: String) -> bool:
	var old := _payload()
	history = {"run_count":maxi(0,count),"last_depth":clampi(depth,0,5),"death_cause":cause.left(128)}
	if not save():
		_restore(old)
		return false
	return true

func save_path() -> String:
	return override_path if not override_path.is_empty() else SAVE_PATH

func mirror_side(row_id: String) -> String:
	if not MIRROR_ROWS.has(row_id):
		return "A"
	var side := str(mirror_sides.get(row_id, "A"))
	return "B" if side == "B" else "A"

func active_node(row_id: String) -> String:
	if not MIRROR_ROWS.has(row_id):
		return ""
	var row: Dictionary = MIRROR_ROWS[row_id]
	return str(row["b"]) if mirror_side(row_id) == "B" else str(row["a"])

func raw_mirror_rank(node_id: String) -> int:
	if not MIRROR_NODES.has(node_id):
		return 0
	return int(mirror_ranks.get(node_id, 0))

## Returns the active rank for `node_id`. If the row is currently flipped to
## the opposite side, this strictly returns 0 so inactive effects never apply.
func mirror_rank(node_id: String) -> int:
	if not MIRROR_NODES.has(node_id):
		return 0
	var spec: Dictionary = MIRROR_NODES[node_id]
	if mirror_side(str(spec["row"])) != str(spec["side"]):
		return 0
	return int(mirror_ranks.get(node_id, 0))

func is_mirror_node_active(node_id: String) -> bool:
	if not MIRROR_NODES.has(node_id):
		return false
	var spec: Dictionary = MIRROR_NODES[node_id]
	return mirror_side(str(spec["row"])) == str(spec["side"])

func has_seen_mirror_b_intro(row_id: String) -> bool:
	return pride_mirror_b_seen.has(row_id)

func pride_b_line_for(row_id: String) -> String:
	if not MIRROR_ROWS.has(row_id):
		return ""
	return str(MIRROR_ROWS[row_id].get("pride_b_line", ""))

func set_mirror_side(row_id: String, target_side: String) -> bool:
	if _read_only:
		last_error = "存档校验失败，原文件已保留"
		return false
	if not MIRROR_ROWS.has(row_id) or (target_side != "A" and target_side != "B"):
		last_error = "无效的圣镜行或面"
		return false
	if mirror_side(row_id) == target_side:
		return true
	var old := _payload()
	var triggered_line := ""
	mirror_sides[row_id] = target_side
	if target_side == "B" and not pride_mirror_b_seen.has(row_id):
		pride_mirror_b_seen.append(row_id)
		triggered_line = pride_b_line_for(row_id)
	_sync_legacy_levels()
	if not save():
		_restore(old)
		return false
	var player := _bound_player.get_ref() as Player if _bound_player != null else null
	if is_instance_valid(player):
		apply_to_player(player)
	if not triggered_line.is_empty():
		last_pride_reaction = triggered_line
		mirror_b_first_flipped.emit(row_id, triggered_line)
	changed.emit()
	return true

func toggle_mirror_side(row_id: String) -> bool:
	if not MIRROR_ROWS.has(row_id):
		last_error = "未知圣镜行"
		return false
	var next_side := "B" if mirror_side(row_id) == "A" else "A"
	return set_mirror_side(row_id, next_side)

func mirror_cost(node_id: String) -> Vector2i:
	if not MIRROR_NODES.has(node_id):
		return Vector2i.ZERO
	var spec: Dictionary = MIRROR_NODES[node_id]
	var current := raw_mirror_rank(node_id)
	var max_rank := int(spec["max_rank"])
	if current >= max_rank:
		return Vector2i.ZERO
	var will_costs: Array = spec["will_costs"]
	var anchor_costs: Array = spec["anchor_costs"]
	return Vector2i(int(will_costs[current]), int(anchor_costs[current]))

func purchase_mirror_blocker(node_id: String) -> String:
	if _read_only:
		return "存档校验失败，原文件已保留"
	if not MIRROR_NODES.has(node_id):
		return "未知圣镜节点"
	var spec: Dictionary = MIRROR_NODES[node_id]
	if raw_mirror_rank(node_id) >= int(spec["max_rank"]):
		return "已达最高等级"
	var price := mirror_cost(node_id)
	if will_shards < price.x or reality_anchors < price.y:
		return "货币不足"
	return ""

func purchase_mirror(node_id: String) -> bool:
	last_error = purchase_mirror_blocker(node_id)
	if not last_error.is_empty():
		return false
	var old := _payload()
	var price := mirror_cost(node_id)
	will_shards -= price.x
	reality_anchors -= price.y
	mirror_ranks[node_id] = raw_mirror_rank(node_id) + 1
	_sync_legacy_levels()
	if not save():
		_restore(old)
		return false
	var player := _bound_player.get_ref() as Player if _bound_player != null else null
	if is_instance_valid(player):
		apply_to_player(player)
	changed.emit()
	return true

## Backwards-compatible forwarder: returns active rank (0 when row is on the other side).
func level(id: String) -> int:
	return mirror_rank(id)

func cost(id: String) -> Vector2i:
	return mirror_cost(id)

## Legacy keepsake slot counts retained as read-only summaries (no longer block purchases).
func slots_used() -> int:
	var active_invested := 0
	for row_id in MIRROR_ROW_IDS:
		if mirror_rank(active_node(row_id)) > 0:
			active_invested += 1
	return active_invested

func slots_capacity() -> int:
	return MIRROR_ROW_IDS.size()

func purchase_blocker(id: String) -> String:
	return purchase_mirror_blocker(id)

func purchase(id: String) -> bool:
	return purchase_mirror(id)

func is_weapon_unlocked(id: String) -> bool:
	return WeaponCatalog.is_valid(id) and unlocked_weapons.has(id)

func get_weapon_level(id: String) -> int:
	if not is_weapon_unlocked(id):
		return 0
	return int(weapon_levels.get(id, WeaponCatalog.MIN_LEVEL))

func unlock_weapon_blocker(id: String) -> String:
	if _read_only:
		return "存档校验失败，原文件已保留"
	if not WeaponCatalog.is_valid(id):
		return "未知武器"
	if is_weapon_unlocked(id):
		return "武器已解锁"
	if will_shards < WeaponCatalog.unlock_cost(id):
		return "货币不足"
	return ""

func upgrade_weapon_blocker(id: String) -> String:
	if _read_only:
		return "存档校验失败，原文件已保留"
	if not WeaponCatalog.is_valid(id):
		return "未知武器"
	if not is_weapon_unlocked(id):
		return "武器未解锁"
	var current_level := get_weapon_level(id)
	if current_level >= WeaponCatalog.MAX_LEVEL:
		return "已达最高等级"
	var anchor_cost := WeaponCatalog.upgrade_anchor_cost(id, current_level)
	if anchor_cost < 0:
		return "无法升级"
	if reality_anchors < anchor_cost:
		return "货币不足"
	return ""

func equip_weapon_blocker(id: String) -> String:
	if _read_only:
		return "存档校验失败，原文件已保留"
	if not WeaponCatalog.is_valid(id):
		return "未知武器"
	if not is_weapon_unlocked(id):
		return "武器未解锁"
	return ""

func _snapshot_weapon_tx() -> Dictionary:
	return {
		"will_shards": will_shards,
		"reality_anchors": reality_anchors,
		"unlocked_weapons": unlocked_weapons.duplicate(),
		"equipped_weapon": equipped_weapon,
		"weapon_levels": weapon_levels.duplicate(),
		"unlocked_aspects": unlocked_aspects.duplicate(),
		"equipped_aspects": equipped_aspects.duplicate(),
		"aspect_ranks": aspect_ranks.duplicate(),
	}

func _restore_weapon_tx(snap: Dictionary) -> void:
	will_shards = int(snap.will_shards)
	reality_anchors = int(snap.reality_anchors)
	unlocked_weapons.assign(snap.unlocked_weapons)
	equipped_weapon = str(snap.equipped_weapon)
	weapon_levels = (snap.weapon_levels as Dictionary).duplicate()
	unlocked_aspects.assign(snap.unlocked_aspects)
	equipped_aspects = (snap.equipped_aspects as Dictionary).duplicate()
	aspect_ranks = (snap.aspect_ranks as Dictionary).duplicate()

func unlock_weapon(id: String) -> bool:
	last_error = unlock_weapon_blocker(id)
	if not last_error.is_empty():
		return false
	var old := _snapshot_weapon_tx()
	will_shards -= WeaponCatalog.unlock_cost(id)
	unlocked_weapons.append(id)
	weapon_levels[id] = WeaponCatalog.MIN_LEVEL
	if not save():
		_restore_weapon_tx(old)
		return false
	changed.emit()
	return true

func upgrade_weapon(id: String) -> bool:
	last_error = upgrade_weapon_blocker(id)
	if not last_error.is_empty():
		return false
	var old := _snapshot_weapon_tx()
	var current_level := get_weapon_level(id)
	reality_anchors -= WeaponCatalog.upgrade_anchor_cost(id, current_level)
	weapon_levels[id] = current_level + 1
	if not save():
		_restore_weapon_tx(old)
		return false
	changed.emit()
	return true

func equip_weapon(id: String) -> bool:
	last_error = equip_weapon_blocker(id)
	if not last_error.is_empty():
		return false
	if equipped_weapon == id:
		return true
	var old := _snapshot_weapon_tx()
	equipped_weapon = id
	if not save():
		_restore_weapon_tx(old)
		return false
	changed.emit()
	return true

func is_aspect_unlocked(aspect_id: String) -> bool:
	if not WeaponAspectCatalog.is_valid(aspect_id):
		return false
	if WeaponAspectCatalog.is_original(aspect_id):
		return true
	return unlocked_aspects.has(aspect_id)

func get_equipped_aspect(weapon_id: String = "") -> String:
	var target_weapon := equipped_weapon if weapon_id.is_empty() else weapon_id
	if not WeaponCatalog.is_valid(target_weapon):
		return ""
	var chosen := str(equipped_aspects.get(target_weapon, ""))
	if WeaponAspectCatalog.belongs_to_weapon(target_weapon, chosen) and is_aspect_unlocked(chosen):
		return chosen
	return WeaponAspectCatalog.default_aspect_for_weapon(target_weapon)

func get_aspect_rank(aspect_id: String) -> int:
	if not WeaponAspectCatalog.is_valid(aspect_id):
		return 0
	if WeaponAspectCatalog.is_original(aspect_id):
		return WeaponAspectCatalog.MIN_RANK
	if not is_aspect_unlocked(aspect_id):
		return 0
	return clampi(int(aspect_ranks.get(aspect_id, WeaponAspectCatalog.MIN_RANK)), WeaponAspectCatalog.MIN_RANK, WeaponAspectCatalog.MAX_RANK)

func unlock_aspect_blocker(aspect_id: String) -> String:
	if _read_only:
		return "存档处于只读保护，暂不能消耗货币"
	var spec := WeaponAspectCatalog.get_spec(aspect_id)
	if spec == null:
		return "未知武器形态"
	if not is_weapon_unlocked(spec.weapon_id):
		return "请先解锁对应武器"
	if is_aspect_unlocked(aspect_id):
		return "该形态已解锁"
	if reality_anchors < spec.unlock_anchor_cost:
		return "现实锚点不足"
	return ""

func upgrade_aspect_blocker(aspect_id: String) -> String:
	if _read_only:
		return "存档处于只读保护，暂不能消耗货币"
	var spec := WeaponAspectCatalog.get_spec(aspect_id)
	if spec == null:
		return "未知武器形态"
	if spec.is_original():
		return "原初形态无需升阶"
	if not is_weapon_unlocked(spec.weapon_id):
		return "请先解锁对应武器"
	if not is_aspect_unlocked(aspect_id):
		return "形态未解锁"
	var current_rank := get_aspect_rank(aspect_id)
	if current_rank >= WeaponAspectCatalog.MAX_RANK:
		return "已达最高等阶"
	var cost := WeaponAspectCatalog.upgrade_cost(aspect_id, current_rank)
	if cost < 0:
		return "已达最高等阶"
	if reality_anchors < cost:
		return "现实锚点不足"
	return ""

func equip_aspect_blocker(weapon_id: String, aspect_id: String) -> String:
	if _read_only:
		return "存档处于只读保护，暂不能切换形态"
	if not WeaponCatalog.is_valid(weapon_id):
		return "未知武器"
	if not WeaponAspectCatalog.belongs_to_weapon(weapon_id, aspect_id):
		return "形态与武器不匹配"
	if not is_weapon_unlocked(weapon_id):
		return "武器未解锁"
	if not is_aspect_unlocked(aspect_id):
		return "形态未解锁"
	return ""

func unlock_aspect(aspect_id: String) -> bool:
	last_error = unlock_aspect_blocker(aspect_id)
	if not last_error.is_empty():
		return false
	var cost := WeaponAspectCatalog.unlock_cost(aspect_id)
	var old := _snapshot_weapon_tx()
	reality_anchors -= cost
	if not unlocked_aspects.has(aspect_id):
		unlocked_aspects.append(aspect_id)
	aspect_ranks[aspect_id] = WeaponAspectCatalog.MIN_RANK
	if not save():
		_restore_weapon_tx(old)
		return false
	changed.emit()
	return true

func upgrade_aspect(aspect_id: String) -> bool:
	last_error = upgrade_aspect_blocker(aspect_id)
	if not last_error.is_empty():
		return false
	var current_rank := get_aspect_rank(aspect_id)
	var cost := WeaponAspectCatalog.upgrade_cost(aspect_id, current_rank)
	var old := _snapshot_weapon_tx()
	reality_anchors -= cost
	aspect_ranks[aspect_id] = current_rank + 1
	if not save():
		_restore_weapon_tx(old)
		return false
	changed.emit()
	return true

func equip_aspect(weapon_id: String, aspect_id: String) -> bool:
	last_error = equip_aspect_blocker(weapon_id, aspect_id)
	if not last_error.is_empty():
		return false
	if get_equipped_aspect(weapon_id) == aspect_id:
		return true
	var old := _snapshot_weapon_tx()
	equipped_aspects[weapon_id] = aspect_id
	if not save():
		_restore_weapon_tx(old)
		return false
	changed.emit()
	return true

func begin_run(run_id: String) -> void:
	if active_run_id == run_id:
		return
	active_run_id = run_id
	defiance_used_count = 0
	defiance_consumed = false
	stubborn_ember_used_in_room = false
	anchor_watch_used = false
	_current_room_key = ""
	_bound_player = null

## Marks entry into a new room so per-room mirror effects (R3-B Stubborn Ember)
## reset across room boundaries while staying spent within the same room.
func begin_room(room_key: String) -> void:
	if room_key.is_empty():
		return
	if room_key != _current_room_key:
		_current_room_key = room_key
		stubborn_ember_used_in_room = false

func reset_room_mirror_state() -> void:
	stubborn_ember_used_in_room = false
	_current_room_key = ""

## A profile exists as soon as anything about the journey is remembered. A
## blank isolated test save must not count, or the title screen would offer
## "continue" on a brand new install.
func has_profile() -> bool:
	if opening_completed or not active_run.is_empty():
		return true
	if int(history.get("run_count",0)) > 0 or not settled_runs.is_empty():
		return true
	if will_shards > 0 or reality_anchors > 0 or not discovered_boons.is_empty():
		return true
	if not visited_realms.is_empty() or not defeated_realms.is_empty() or not introduced_realms.is_empty() or reconciled:
		return true
	if not pride_mirror_b_seen.is_empty():
		return true
	if unlocked_keepsakes.size() > 1 or equipped_keepsake != KeepsakeCatalog.DEFAULT_KEEPSAKE_ID:
		return true
	for id in keepsake_clears:
		if int(keepsake_clears[id]) > 0:
			return true
	if int(keepsake_stats.get("rift_entries", 0)) > 0 or int(keepsake_stats.get("flawless_clears", 0)) > 0 \
			or int(keepsake_stats.get("deaths", 0)) > 0 or bool(keepsake_stats.get("climax_reached", false)):
		return true
	var enc_map: Dictionary = keepsake_stats.get("realm_encounters", {})
	for realm_key in enc_map:
		if int(enc_map[realm_key]) > 0:
			return true
	for row_id in MIRROR_ROW_IDS:
		if mirror_side(row_id) == "B":
			return true
	for id in MIRROR_NODES:
		if raw_mirror_rank(id) > 0:
			return true
	if unlocked_weapons.size() > 1:
		return true
	for id in weapon_levels:
		if int(weapon_levels[id]) > WeaponCatalog.MIN_LEVEL:
			return true
	if unlocked_aspects.size() > WeaponAspectCatalog.default_unlocked_ids().size():
		return true
	for aid in aspect_ranks:
		if int(aspect_ranks[aid]) > WeaponAspectCatalog.MIN_RANK:
			return true
	if EdictCatalog.total_heat(selected_heat_ranks) > 0 or not heat_bounties.is_empty():
		return true
	return false

func has_active_run() -> bool:
	return not active_run.is_empty()

func has_affordable_upgrade() -> bool:
	for id in MIRROR_NODES:
		if purchase_mirror_blocker(id).is_empty():
			return true
	return false

func has_affordable_weapon_action() -> bool:
	for id in WeaponCatalog.IDS:
		if unlock_weapon_blocker(id).is_empty() or upgrade_weapon_blocker(id).is_empty():
			return true
	for spec in WeaponAspectCatalog.all():
		if unlock_aspect_blocker(spec.id).is_empty() or upgrade_aspect_blocker(spec.id).is_empty():
			return true
	return false

func mark_opening_completed(first_room: Dictionary = {}, run_history: Dictionary = {}) -> bool:
	if not first_room.is_empty():
		return _save_active_run(first_room, true, run_history)
	if opening_completed:
		return true
	var old := _payload()
	opening_completed = true
	if not save():
		_restore(old)
		return false
	changed.emit()
	return true

## Persists one room-start snapshot. Rejecting a malformed snapshot keeps the
## previous valid checkpoint so a broken caller can never destroy the run.
func save_active_run(snapshot: Dictionary) -> bool:
	return _save_active_run(snapshot, false, {})

func _save_active_run(snapshot: Dictionary, completes_opening: bool, run_history: Dictionary) -> bool:
	if _read_only:
		return false
	var settled := {}
	for id in settled_runs:
		settled[id] = true
	if not _valid_active_run(snapshot,settled):
		last_error = "残局快照无效"
		return false
	var old := _payload()
	var was_defiance := defiance_consumed
	var was_defiance_used := defiance_used_count
	var was_anchor_watch := anchor_watch_used
	var prior_run_id := active_run_id
	opening_completed = opening_completed or completes_opening
	if not run_history.is_empty():
		history = run_history.duplicate()
	active_run = snapshot.duplicate(true)
	active_run_id = str(active_run.get("run_id",""))
	if active_run.has("defiance_used_count"):
		defiance_used_count = clampi(int(active_run.get("defiance_used_count", 0)), 0, 3)
	elif active_run.has("defiance_consumed"):
		defiance_used_count = maxi(defiance_used_count, 1) if bool(active_run.get("defiance_consumed", false)) else 0
	var max_charges := defiance_charges_max()
	defiance_consumed = (defiance_used_count >= max_charges) if max_charges > 0 else bool(active_run.get("defiance_consumed", defiance_consumed))
	if active_run.has("anchor_watch_used"):
		anchor_watch_used = bool(active_run.get("anchor_watch_used", false)) or (was_anchor_watch and active_run_id == prior_run_id)
	if not save():
		_restore(old)
		if active_run_id == prior_run_id:
			if was_defiance_used > defiance_used_count:
				defiance_used_count = was_defiance_used
			if was_defiance:
				defiance_consumed = true
			if was_anchor_watch:
				anchor_watch_used = true
		return false
	changed.emit()
	return true

func clear_active_run() -> bool:
	if active_run.is_empty() and active_run_id.is_empty():
		return true
	var old := _payload()
	active_run = {}
	active_run_id = ""
	if not save():
		_restore(old)
		return false
	changed.emit()
	return true

## Title-screen "new game". The current valid file is copied to .bak first, so a
## confirmed reset can never destroy the only copy of the player's journey.
func reset_profile() -> bool:
	var path := save_path()
	var absolute := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path) and not _read_payload(path).is_empty():
		if DirAccess.copy_absolute(absolute,absolute+".bak") != OK:
			last_error = "无法备份旧档"
			return false
	var old := _payload()
	var was_read_only := _read_only
	will_shards = 0
	reality_anchors = 0
	_reset_mirror_defaults()
	_reset_weapon_defaults()
	_reset_keepsake_defaults()
	_reset_edict_defaults()
	settled_runs.clear()
	history = {"run_count":0,"last_depth":0,"death_cause":""}
	discovered_boons.clear()
	visited_realms.clear()
	defeated_realms.clear()
	introduced_realms.clear()
	reconciled = false
	opening_completed = false
	active_run = {}
	active_run_id = ""
	defiance_used_count = 0
	defiance_consumed = false
	stubborn_ember_used_in_room = false
	_current_room_key = ""
	last_migrated_from_version = 0
	last_migration_anchor_refund = 0
	codex_save_pending = false
	_bound_player = null
	_read_only = false
	if not save():
		_read_only = was_read_only
		_restore(old)
		return false
	changed.emit()
	return true

func settle_run(run_id: String,will: int,anchors: int,run_history: Dictionary = {}) -> bool:
	if run_id.is_empty() or run_id.length()>128 or will<0 or anchors<0 or _read_only:
		return false
	if settled_runs.has(run_id):
		return false
	if will_shards+will>1000000000 or reality_anchors+anchors>1000000000:
		return false
	var old := _payload()
	will_shards += will
	reality_anchors += anchors
	settled_runs.append(run_id)
	if str(active_run.get("run_id","")) == run_id:
		active_run = {}
		active_run_id = ""
	if not run_history.is_empty():
		history = run_history.duplicate()
	# Keep the complete ledger: evicting old IDs would make a replay payable again.
	if not save():
		_restore(old)
		return false
	changed.emit()
	return true

func is_edicts_unlocked() -> bool:
	return reconciled


func edict_rank(edict_id: String) -> int:
	return EdictCatalog.rank_of(selected_heat_ranks, edict_id)


func selected_total_heat() -> int:
	if not reconciled:
		return 0
	return EdictCatalog.total_heat(selected_heat_ranks)


func active_edict_snapshot() -> Dictionary:
	return EdictCatalog.active_snapshot(selected_heat_ranks, reconciled)


func set_edict_rank(edict_id: String, rank: int, persist := true) -> bool:
	if _read_only or not reconciled or not EdictCatalog.is_valid_edict(edict_id):
		return false
	var clamped := clampi(rank, 0, EdictCatalog.max_rank(edict_id))
	if edict_rank(edict_id) == clamped:
		return true
	var old := _payload()
	selected_heat_ranks = EdictCatalog.sanitize_ranks(selected_heat_ranks)
	selected_heat_ranks[edict_id] = clamped
	if persist and not save():
		_restore(old)
		return false
	changed.emit()
	return true


func adjust_edict_rank(edict_id: String, delta: int, persist := true) -> bool:
	if not EdictCatalog.is_valid_edict(edict_id) or delta == 0:
		return false
	return set_edict_rank(edict_id, edict_rank(edict_id) + delta, persist)


func reset_edicts(persist := true) -> bool:
	if _read_only or not reconciled:
		return false
	if EdictCatalog.total_heat(selected_heat_ranks) == 0:
		return true
	var old := _payload()
	selected_heat_ranks = EdictCatalog.default_ranks()
	if persist and not save():
		_restore(old)
		return false
	changed.emit()
	return true


func active_bounty_tier(weapon_id: String = "") -> int:
	var wid := equipped_weapon if weapon_id.is_empty() else weapon_id
	return EdictCatalog.active_bounty_tier(heat_bounties, wid)


func bounty_slot_claimed(weapon_id: String, tier: int, boss_slot: String) -> bool:
	var wid := equipped_weapon if weapon_id.is_empty() else weapon_id
	return EdictCatalog.is_bounty_claimed(heat_bounties, wid, tier, boss_slot)


func bounty_tier_status(weapon_id: String = "", tier: int = -1, heat_override: int = -1) -> Dictionary:
	var wid := equipped_weapon if weapon_id.is_empty() else weapon_id
	var active_tier := active_bounty_tier(wid)
	var all_cleared := active_tier == 0
	var display_tier := EdictCatalog.MAX_BOUNTY_TIER if all_cleared else (active_tier if tier <= 0 else clampi(tier, 1, EdictCatalog.MAX_BOUNTY_TIER))
	var claimed_map: Dictionary = {}
	var claimed_count := 0
	for slot in EdictCatalog.BOSS_SLOTS:
		var done := true if all_cleared and tier <= 0 else bounty_slot_claimed(wid, display_tier, slot)
		claimed_map[slot] = done
		if done:
			claimed_count += 1
	var current_heat := selected_total_heat() if heat_override < 0 else maxi(0, heat_override)
	return {
		"weapon_id": wid,
		"tier": display_tier,
		"active_tier": active_tier,
		"all_cleared": all_cleared,
		"claimed_slots": claimed_map,
		"claimed_count": claimed_count,
		"total_slots": EdictCatalog.BOSS_SLOTS.size(),
		"current_heat": current_heat,
		"eligible": reconciled and not all_cleared and current_heat >= active_tier,
	}


## Immediately grants Realization Anchors and marks the first-clear bounty checkbox
## for (weapon_id, target_tier, boss_slot). Idempotent across save/reload so
## quitting and re-entering can never farm the same bounty twice.
func claim_heat_bounty(weapon_id: String, run_total_heat: int, boss_slot: String, locked_tier: int = -1, persist := true) -> Dictionary:
	var wid := equipped_weapon if weapon_id.is_empty() else weapon_id
	if _read_only:
		return {"claimed": false, "reason": "read_only"}
	if not reconciled:
		return {"claimed": false, "reason": "locked"}
	if not WeaponCatalog.is_valid(wid) or not EdictCatalog.is_valid_boss_slot(boss_slot):
		return {"claimed": false, "reason": "invalid_args"}
	var target_tier := locked_tier if locked_tier > 0 else active_bounty_tier(wid)
	if target_tier < 1 or target_tier > EdictCatalog.MAX_BOUNTY_TIER:
		return {"claimed": false, "reason": "all_cleared"}
	if run_total_heat < target_tier:
		return {"claimed": false, "reason": "insufficient_heat", "required_heat": target_tier}
	if bounty_slot_claimed(wid, target_tier, boss_slot):
		return {"claimed": false, "reason": "already_claimed", "tier": target_tier}
	var reward := EdictCatalog.BOUNTY_ANCHOR_REWARD
	if reality_anchors + reward > 1000000000:
		return {"claimed": false, "reason": "cap_reached"}
	var old := _payload()
	if not heat_bounties.has(wid) or not (heat_bounties[wid] is Dictionary):
		heat_bounties[wid] = {}
	var tier_key := str(target_tier)
	var slots: Array[String] = []
	var existing: Variant = (heat_bounties[wid] as Dictionary).get(tier_key, [])
	if existing is Array:
		for s in existing:
			var ss := str(s)
			if EdictCatalog.is_valid_boss_slot(ss) and not slots.has(ss):
				slots.append(ss)
	slots.append(boss_slot)
	(heat_bounties[wid] as Dictionary)[tier_key] = slots
	reality_anchors += reward
	if persist and not save():
		_restore(old)
		return {"claimed": false, "reason": "save_failed"}
	changed.emit()
	return {
		"claimed": true,
		"weapon_id": wid,
		"tier": target_tier,
		"boss_slot": boss_slot,
		"anchors_granted": reward,
		"next_active_tier": active_bounty_tier(wid),
	}


func maximum_health() -> float:
	return 100.0 + 10.0 * mirror_rank("resolve")

func mirror_starting_mind_dust() -> int:
	return [0, 40, 80, 120][mirror_rank("order_ration")]

func keepsake_starting_mind_dust(keepsake_id: String = "") -> int:
	var id := equipped_keepsake if keepsake_id.is_empty() else keepsake_id
	if not is_keepsake_unlocked(id):
		return 0
	return KeepsakeCatalog.starting_mind_dust(id, keepsake_rank(id))

func starting_mind_dust() -> int:
	return mirror_starting_mind_dust() + keepsake_starting_mind_dust()

func is_keepsake_unlocked(id: String) -> bool:
	return KeepsakeCatalog.is_valid(id) and unlocked_keepsakes.has(id)

func keepsake_clear_count(id: String) -> int:
	if not KeepsakeCatalog.is_valid(id):
		return 0
	return maxi(0, int(keepsake_clears.get(id, 0)))

func keepsake_rank(id: String) -> int:
	return KeepsakeCatalog.rank_for_clears(keepsake_clear_count(id))

func keepsake_unlock_counters() -> Dictionary:
	var enc_copy := {"0": 0, "1": 0, "2": 0, "3": 0}
	var raw_enc: Variant = keepsake_stats.get("realm_encounters", {})
	if raw_enc is Dictionary:
		for k in ["0", "1", "2", "3"]:
			enc_copy[k] = maxi(0, int((raw_enc as Dictionary).get(k, 0)))
	return {
		"defeated_realms": defeated_realms.duplicate(),
		"realm_encounters": enc_copy,
		"rift_entries": maxi(0, int(keepsake_stats.get("rift_entries", 0))),
		"flawless_clears": maxi(0, int(keepsake_stats.get("flawless_clears", 0))),
		"deaths": maxi(0, int(keepsake_stats.get("deaths", 0))),
		"climax_reached": bool(keepsake_stats.get("climax_reached", false)),
	}

func equip_keepsake(id: String, persist := true) -> bool:
	if _read_only or not is_keepsake_unlocked(id):
		return false
	if equipped_keepsake == id:
		return true
	var old := _payload()
	equipped_keepsake = id
	if persist and not save():
		_restore(old)
		return false
	if _bound_player != null:
		var bound := _bound_player.get_ref() as Player
		if is_instance_valid(bound):
			apply_to_player(bound)
	keepsake_equipped_changed.emit(equipped_keepsake)
	changed.emit()
	return true

## Atomically persists both the equipped keepsake and the updated active_run snapshot in one save().
## On any validation or disk failure, restores the previous profile while preserving in-run revive flags.
func commit_keepsake_swap(new_id: String, snapshot: Dictionary = {}) -> bool:
	if _read_only or not is_keepsake_unlocked(new_id):
		return false
	if not snapshot.is_empty():
		var settled := {}
		for sid in settled_runs:
			settled[sid] = true
		if not _valid_active_run(snapshot, settled):
			last_error = "残局快照无效"
			return false
	var old := _payload()
	var was_defiance := defiance_consumed
	var was_defiance_used := defiance_used_count
	var was_anchor_watch := anchor_watch_used
	var prior_run_id := active_run_id
	equipped_keepsake = new_id
	if not snapshot.is_empty():
		active_run = snapshot.duplicate(true)
		active_run_id = str(active_run.get("run_id", ""))
	if not save():
		_restore(old)
		if active_run_id == prior_run_id:
			if was_defiance_used > defiance_used_count:
				defiance_used_count = was_defiance_used
			if was_defiance:
				defiance_consumed = true
			if was_anchor_watch:
				anchor_watch_used = true
		return false
	if _bound_player != null:
		var bound := _bound_player.get_ref() as Player
		if is_instance_valid(bound):
			apply_to_player(bound)
	keepsake_equipped_changed.emit(equipped_keepsake)
	changed.emit()
	return true

func _sync_keepsake_dedup_run(run_id: String) -> void:
	if str(keepsake_stats.get("dedup_run_id", "")) != run_id:
		keepsake_stats["dedup_run_id"] = run_id
		keepsake_stats["dedup_clear_rooms"] = []
		keepsake_stats["dedup_encounter_floors"] = []

## Atomically records a combat room clear (and optional flawless clear) once per (run_id, room_key),
## preventing quit-and-resume farming of persistent keepsake clear ranks or flawless unlocks.
func record_keepsake_room_clear_once(run_id: String, room_key: String, id: String = "", flawless := false, persist := true) -> Dictionary:
	var target := equipped_keepsake if id.is_empty() else id
	if _read_only or run_id.is_empty() or room_key.is_empty():
		return {"counted": false, "rank": keepsake_rank(target), "unlocked": []}
	var old := _payload()
	var was_defiance := defiance_consumed
	var was_defiance_used := defiance_used_count
	var was_anchor_watch := anchor_watch_used
	var prior_run_id := active_run_id
	_sync_keepsake_dedup_run(run_id)
	var rooms: Array = keepsake_stats.get("dedup_clear_rooms", [])
	if rooms.has(room_key):
		return {"counted": false, "rank": keepsake_rank(target), "unlocked": []}
	rooms.append(room_key)
	keepsake_stats["dedup_clear_rooms"] = rooms
	var prev_rank := keepsake_rank(target)
	var next_rank := prev_rank
	if is_keepsake_unlocked(target):
		var next_clears := mini(keepsake_clear_count(target) + 1, 1000000)
		keepsake_clears[target] = next_clears
		next_rank = KeepsakeCatalog.rank_for_clears(next_clears)
	if flawless:
		keepsake_stats["flawless_clears"] = mini(int(keepsake_stats.get("flawless_clears", 0)) + 1, 1000000)
	var newly := _evaluate_keepsake_unlocks()
	if persist and not save():
		_restore(old)
		if active_run_id == prior_run_id:
			if was_defiance_used > defiance_used_count:
				defiance_used_count = was_defiance_used
			if was_defiance:
				defiance_consumed = true
			if was_anchor_watch:
				anchor_watch_used = true
		return {"counted": false, "rank": prev_rank, "unlocked": []}
	if next_rank > prev_rank:
		keepsake_ranked_up.emit(target, next_rank)
	for uid in newly:
		keepsake_unlocked.emit(uid)
	changed.emit()
	return {"counted": true, "rank": next_rank, "unlocked": newly}

## Atomically records a realm encounter once per (run_id, floor_idx) across quit-and-resume cycles.
func record_realm_encounter_once(run_id: String, floor_idx: int, realm: int, persist := true) -> Array[String]:
	if _read_only or run_id.is_empty() or floor_idx < 0 or floor_idx > 3 or realm < 0 or realm > 3:
		return []
	var old := _payload()
	var was_defiance := defiance_consumed
	var was_defiance_used := defiance_used_count
	var was_anchor_watch := anchor_watch_used
	var prior_run_id := active_run_id
	_sync_keepsake_dedup_run(run_id)
	var floors: Array = keepsake_stats.get("dedup_encounter_floors", [])
	if floors.has(floor_idx):
		return []
	floors.append(floor_idx)
	keepsake_stats["dedup_encounter_floors"] = floors
	if not keepsake_stats.has("realm_encounters") or not (keepsake_stats["realm_encounters"] is Dictionary):
		keepsake_stats["realm_encounters"] = {"0": 0, "1": 0, "2": 0, "3": 0}
	var key := str(realm)
	var enc_dict: Dictionary = keepsake_stats["realm_encounters"]
	enc_dict[key] = mini(int(enc_dict.get(key, 0)) + 1, 1000000)
	var newly := _evaluate_keepsake_unlocks()
	if persist and not save():
		_restore(old)
		if active_run_id == prior_run_id:
			if was_defiance_used > defiance_used_count:
				defiance_used_count = was_defiance_used
			if was_defiance:
				defiance_consumed = true
			if was_anchor_watch:
				anchor_watch_used = true
		return []
	for uid in newly:
		keepsake_unlocked.emit(uid)
	changed.emit()
	return newly

func record_keepsake_clear(id: String = "", persist := true) -> int:
	var target := equipped_keepsake if id.is_empty() else id
	if _read_only or not is_keepsake_unlocked(target):
		return 0
	var old := _payload()
	var prev_clears := keepsake_clear_count(target)
	var prev_rank := KeepsakeCatalog.rank_for_clears(prev_clears)
	var next_clears := mini(prev_clears + 1, 1000000)
	keepsake_clears[target] = next_clears
	var next_rank := KeepsakeCatalog.rank_for_clears(next_clears)
	if persist and not save():
		_restore(old)
		return prev_rank
	if next_rank > prev_rank:
		keepsake_ranked_up.emit(target, next_rank)
	changed.emit()
	return next_rank

func _evaluate_keepsake_unlocks() -> Array[String]:
	var newly_unlocked: Array[String] = []
	var counters := keepsake_unlock_counters()
	for id in KeepsakeCatalog.IDS:
		if unlocked_keepsakes.has(id):
			continue
		if KeepsakeCatalog.meets_unlock_condition(id, counters):
			unlocked_keepsakes.append(id)
			if not keepsake_clears.has(id):
				keepsake_clears[id] = 0
			newly_unlocked.append(id)
	return newly_unlocked

func _commit_keepsake_stat_change(old: Dictionary, persist: bool) -> Array[String]:
	var newly := _evaluate_keepsake_unlocks()
	if persist and not save():
		_restore(old)
		return []
	for id in newly:
		keepsake_unlocked.emit(id)
	changed.emit()
	return newly

func record_realm_encounter(realm: int, persist := true) -> Array[String]:
	if _read_only or realm < 0 or realm > 3:
		return []
	var old := _payload()
	if not keepsake_stats.has("realm_encounters") or not (keepsake_stats["realm_encounters"] is Dictionary):
		keepsake_stats["realm_encounters"] = {"0": 0, "1": 0, "2": 0, "3": 0}
	var key := str(realm)
	var enc_dict: Dictionary = keepsake_stats["realm_encounters"]
	enc_dict[key] = mini(int(enc_dict.get(key, 0)) + 1, 1000000)
	return _commit_keepsake_stat_change(old, persist)

func record_rift_entry(persist := true) -> Array[String]:
	if _read_only:
		return []
	var old := _payload()
	keepsake_stats["rift_entries"] = mini(int(keepsake_stats.get("rift_entries", 0)) + 1, 1000000)
	return _commit_keepsake_stat_change(old, persist)

func record_flawless_clear(persist := true) -> Array[String]:
	if _read_only:
		return []
	var old := _payload()
	keepsake_stats["flawless_clears"] = mini(int(keepsake_stats.get("flawless_clears", 0)) + 1, 1000000)
	return _commit_keepsake_stat_change(old, persist)

func record_death_for_keepsakes(persist := true) -> Array[String]:
	if _read_only:
		return []
	var old := _payload()
	keepsake_stats["deaths"] = mini(int(keepsake_stats.get("deaths", 0)) + 1, 1000000)
	return _commit_keepsake_stat_change(old, persist)

func record_climax_reached(persist := true) -> Array[String]:
	if _read_only:
		return []
	if bool(keepsake_stats.get("climax_reached", false)):
		return []
	var old := _payload()
	keepsake_stats["climax_reached"] = true
	return _commit_keepsake_stat_change(old, persist)

func unlock_keepsake_direct(id: String, persist := true) -> bool:
	if _read_only or not KeepsakeCatalog.is_valid(id):
		return false
	if unlocked_keepsakes.has(id):
		return true
	var old := _payload()
	unlocked_keepsakes.append(id)
	if not keepsake_clears.has(id):
		keepsake_clears[id] = 0
	if persist and not save():
		_restore(old)
		return false
	keepsake_unlocked.emit(id)
	changed.emit()
	return true

func starting_rerolls() -> int:
	return mirror_rank("reroll")

func starting_door_rerolls() -> int:
	return mirror_rank("reroute_authority")

func defiance_charges_max() -> int:
	return mirror_rank("defiance")

func defiance_remaining() -> int:
	return maxi(0, defiance_charges_max() - defiance_used_count)

func first_edge_damage_bonus() -> float:
	return [0.0, 0.10, 0.20, 0.30][mirror_rank("first_edge")]

func scar_resonance_per_10pct() -> float:
	return [0.0, 0.04, 0.06, 0.08][mirror_rank("scar_resonance")]

func breathing_mend_ratio() -> float:
	return [0.0, 0.08, 0.14, 0.20, 0.26, 0.32][mirror_rank("breathing_mend")]

func reflex_cd_reduction() -> float:
	return [0.0, 0.10, 0.18, 0.25][mirror_rank("reflex")]

func reflex_recharge_multiplier() -> float:
	var reduction := reflex_cd_reduction()
	return 1.0 / (1.0 - reduction) if reduction > 0.0 else 1.0

func unbalanced_counter_damage_bonus() -> float:
	return [0.0, 0.25, 0.40, 0.55][mirror_rank("unbalanced_counter")]

func focus_multiplier_bonus() -> float:
	return [0.0, 0.12, 0.24, 0.36][mirror_rank("focus")]

func emotion_confluence_bonus() -> float:
	return [0.0, 0.15, 0.30, 0.45][mirror_rank("emotion_confluence")]

func renunciation_reward() -> Dictionary:
	var rank := mirror_rank("renunciation")
	if rank <= 0:
		return {}
	return {
		"rank": rank,
		"max_health_add": [0, 15, 20, 25][rank],
		"mind_dust": [0, 45, 65, 85][rank],
	}

func rare_epic_rate_bonus() -> float:
	return [0.0, 0.10, 0.20, 0.30][mirror_rank("edict_selection")]

func dual_legendary_rate_bonus() -> float:
	return [0.0, 0.08, 0.16, 0.24][mirror_rank("twin_resonance")]

func mirror_runtime_bonuses() -> Dictionary:
	var renounce := renunciation_reward()
	return {
		"first_edge_bonus": first_edge_damage_bonus(),
		"scar_resonance_per_10pct": scar_resonance_per_10pct(),
		"breathing_mend_ratio": breathing_mend_ratio(),
		"unbalanced_counter_bonus": unbalanced_counter_damage_bonus(),
		"focus_weakpoint_bonus": focus_multiplier_bonus(),
		"privileged_status_add": emotion_confluence_bonus(),
		"renunciation_rank": int(renounce.get("rank", 0)),
		"renunciation_hp": int(renounce.get("max_health_add", 0)),
		"renunciation_dust": int(renounce.get("mind_dust", 0)),
		"rare_epic_rate_bonus": rare_epic_rate_bonus(),
		"dual_legendary_rate_bonus": dual_legendary_rate_bonus(),
	}

## Retained for backwards API compatibility; R1-A is now Flawless Edge damage bonus.
func starting_boon(_rng: RandomNumberGenerator) -> BoonData:
	return null

func apply_to_player(player: Player) -> void:
	if not is_instance_valid(player):
		return
	_bound_player = weakref(player)
	var hp := player.health.health
	var reflex := mirror_rank("reflex")
	var focus_bonus := focus_multiplier_bonus()
	player.stats.set_modifier(&"meta_talents",{
		Stats.MAX_HEALTH:{"add":10.0 * mirror_rank("resolve")},
		Stats.DASH_RECHARGE:{"mul":reflex_recharge_multiplier()},
		Stats.CRIT_MULTIPLIER:{"mul":1.0 + focus_bonus}})
	# Changing MAX_HEALTH normally heals by the delta; room rebinding must not heal.
	player.health.health = minf(hp,player.health.max_health)
	if not player.dash.has_meta("meta_base_capacity"):
		var base_cap := int(player.dash.base_max_charges()) if player.dash.has_method("base_max_charges") else player.dash.max_charges
		player.dash.set_meta("meta_base_capacity", base_cap)
	player.dash.set_max_charges(int(player.dash.get_meta("meta_base_capacity"))+(1 if reflex>=3 else 0))
	if player.boons != null and player.boons.has_method("set_mirror_bonuses"):
		player.boons.set_mirror_bonuses(mirror_runtime_bonuses())
	player.health.lethal_guard = _prevent_death.bind(player)
	var eq_aspect := get_equipped_aspect(equipped_weapon)
	player.equip_weapon(equipped_weapon, get_weapon_level(equipped_weapon), eq_aspect, get_aspect_rank(eq_aspect))

func _prevent_death(_context: Dictionary,player: Player) -> float:
	if defiance_remaining() > 0 and not active_run_id.is_empty():
		defiance_used_count += 1
		defiance_consumed = defiance_used_count >= defiance_charges_max()
		player.health.grant_revival_invulnerability(1.5)
		# Defer feedback until Health has restored HP and emitted accurate damage context.
		revived.emit.call_deferred(player)
		return player.health.max_health * 0.5
	if mirror_rank("stubborn_ember") > 0 and not stubborn_ember_used_in_room and not active_run_id.is_empty():
		stubborn_ember_used_in_room = true
		player.health.grant_revival_invulnerability(0.6)
		revived.emit.call_deferred(player)
		return player.health.max_health * 0.3
	if equipped_keepsake == "anchor_watch" and is_keepsake_unlocked("anchor_watch") \
			and not anchor_watch_used and not active_run_id.is_empty():
		anchor_watch_used = true
		var heal := minf(KeepsakeCatalog.anchor_revive_heal("anchor_watch", keepsake_rank("anchor_watch")), player.health.max_health)
		player.health.grant_revival_invulnerability(KeepsakeCatalog.anchor_revive_invuln("anchor_watch"))
		anchor_watch_triggered.emit.call_deferred(player, heal)
		revived.emit.call_deferred(player)
		return heal
	if player != null and player.boons != null and player.boons.rift != null and player.boons.rift.consume_extra_defiance():
		player.boons.rift.defiance_triggered.emit.call_deferred(player)
		revived.emit.call_deferred(player)
		return player.health.max_health * 0.4
	return 0.0

func describe(id: String) -> String:
	var r := raw_mirror_rank(id)
	match id:
		"first_edge":
			var pct: int = [0, 10, 20, 30][r]
			return "满血或拥有护盾时，全伤害 +%d%%（10/20/30%%）。" % pct
		"scar_resonance":
			var pct: int = [0, 4, 6, 8][r]
			return "每损失 10%% 生命，全伤害与暴击率 +%d%%（4/6/8%%）。" % pct
		"resolve":
			return "初始最大生命 +%d（每级 +10，满级 +50 HP）。" % (10 * r)
		"breathing_mend":
			var pct: int = [0, 8, 14, 20, 26, 32][r]
			return "每清 1 个战斗房，回复已损生命的 %d%%（8/14/20/26/32%%）。" % pct
		"defiance":
			return "整局 %d 次抵御致死打击，回复 50%% 生命并获得 1.5s 无敌。" % r
		"stubborn_ember":
			return "每个房间限 1 次濒死复活，回复 30% 生命（不消耗全局次数，跨房重置）。"
		"reflex":
			var cd: int = [0, 10, 18, 25][r]
			return "冲刺冷却 -%d%%（10/18/25%%），满级冲刺充能 +1。" % cd
		"unbalanced_counter":
			var dmg: int = [0, 25, 40, 55][r]
			return "极限擦弹冲刺触发 0.8s 微慢动作，下 2s 全伤害 +%d%%（25/40/55%%）。" % dmg
		"focus":
			var pct: int = [0, 12, 24, 36][r]
			return "弱点/爆头与暴击倍率 +%d%%（12/24/36%%）。" % pct
		"emotion_confluence":
			var pct: int = [40, 55, 70, 85][r]
			return "敌人挂 >=2 种心魔状态时，特权增伤提至 +%d%%（55/70/85%%）。" % pct
		"order_ration":
			var dust: int = [0, 40, 80, 120][r]
			return "每局开局自带 +%d 思绪尘（40/80/120）。" % dust
		"renunciation":
			var hp_add: int = [0, 15, 20, 25][r]
			var dust: int = [0, 45, 65, 85][r]
			return "选牌跳过转为「断舍离」：永久 +%d 最大生命与 +%d 思绪尘。" % [hp_add, dust]
		"edict_selection":
			var pct: int = [0, 10, 20, 30][r]
			return "常规祝福稀有/史诗出现率 +%d%%（10/20/30%%）。" % pct
		"twin_resonance":
			var pct: int = [0, 8, 16, 24][r]
			return "双重祝福（Dual）与传说祝福出现率 +%d%%（8/16/24%%）。" % pct
		"reroll":
			return "每局自带 %d 枚选牌骰子（重抽祝福 / 共振 / 商店货架）。" % r
		"reroute_authority":
			return "每局自带 %d 枚门扉骰子（出口门前按 R 重掷门顶奖励，去重保快照）。" % r
	return ""

func _payload() -> Dictionary:
	return {
		"version": VERSION,
		"will_shards": will_shards,
		"reality_anchors": reality_anchors,
		"mirror_sides": mirror_sides.duplicate(),
		"mirror_ranks": mirror_ranks.duplicate(),
		"pride_mirror_b_seen": pride_mirror_b_seen.duplicate(),
		"unlocked_weapons": unlocked_weapons.duplicate(),
		"equipped_weapon": equipped_weapon,
		"weapon_levels": weapon_levels.duplicate(),
		"unlocked_aspects": unlocked_aspects.duplicate(),
		"equipped_aspects": equipped_aspects.duplicate(),
		"aspect_ranks": aspect_ranks.duplicate(),
		"unlocked_keepsakes": unlocked_keepsakes.duplicate(),
		"equipped_keepsake": equipped_keepsake,
		"keepsake_clears": keepsake_clears.duplicate(),
		"keepsake_stats": keepsake_stats.duplicate(true),
		"selected_heat_ranks": EdictCatalog.sanitize_ranks(selected_heat_ranks),
		"heat_bounties": EdictCatalog.sanitize_bounties(heat_bounties),
		"settled_runs": settled_runs.duplicate(),
		"history": history.duplicate(),
		"discovered_boons": discovered_boons.duplicate(),
		"archive": archive_snapshot(),
		"opening_completed": opening_completed,
		"active_run": active_run.duplicate(true),
	}

func _restore(payload: Dictionary) -> void:
	will_shards = int(payload.will_shards)
	reality_anchors = int(payload.reality_anchors)
	last_migrated_from_version = 1 if bool(payload.get("_migrated_from_v1", false)) else 0
	last_migration_anchor_refund = int(payload.get("_migration_anchor_refund", 0))
	mirror_sides = {}
	var raw_sides: Dictionary = payload.get("mirror_sides", {})
	for row_id in MIRROR_ROW_IDS:
		var side := str(raw_sides.get(row_id, "A"))
		mirror_sides[row_id] = "B" if side == "B" else "A"
	mirror_ranks = {}
	var raw_ranks: Dictionary = payload.get("mirror_ranks", {})
	for node_id in MIRROR_NODES:
		var spec: Dictionary = MIRROR_NODES[node_id]
		mirror_ranks[node_id] = clampi(int(raw_ranks.get(node_id, 0)), 0, int(spec["max_rank"]))
	pride_mirror_b_seen.clear()
	var raw_seen: Variant = payload.get("pride_mirror_b_seen", [])
	if raw_seen is Array:
		for row_id in raw_seen:
			var key := str(row_id)
			if MIRROR_ROWS.has(key) and not pride_mirror_b_seen.has(key):
				pride_mirror_b_seen.append(key)
	_sync_legacy_levels()
	if payload.has("unlocked_weapons"):
		var restored_unlocked: Array[String] = []
		for id in payload.unlocked_weapons:
			restored_unlocked.append(str(id))
		unlocked_weapons = restored_unlocked
	else:
		unlocked_weapons = [WeaponCatalog.DEFAULT_WEAPON_ID]
	equipped_weapon = str(payload.equipped_weapon) if payload.has("equipped_weapon") else WeaponCatalog.DEFAULT_WEAPON_ID
	var raw_weapon_levels: Dictionary = payload.get("weapon_levels", {})
	weapon_levels = {}
	for id in unlocked_weapons:
		weapon_levels[id] = int(raw_weapon_levels.get(id, WeaponCatalog.MIN_LEVEL))
	var restored_aspects: Array[String] = WeaponAspectCatalog.default_unlocked_ids()
	if payload.has("unlocked_aspects"):
		for item in payload.unlocked_aspects:
			var aid := str(item)
			if WeaponAspectCatalog.is_valid(aid) and not restored_aspects.has(aid):
				restored_aspects.append(aid)
	unlocked_aspects = restored_aspects
	var raw_equipped_aspects: Dictionary = payload.get("equipped_aspects", {})
	equipped_aspects = {}
	for wid in WeaponCatalog.IDS:
		var chosen := str(raw_equipped_aspects.get(wid, ""))
		if WeaponAspectCatalog.belongs_to_weapon(wid, chosen) and unlocked_aspects.has(chosen):
			equipped_aspects[wid] = chosen
		else:
			equipped_aspects[wid] = WeaponAspectCatalog.default_aspect_for_weapon(wid)
	var raw_aspect_ranks: Dictionary = payload.get("aspect_ranks", {})
	aspect_ranks = {}
	for aid in unlocked_aspects:
		if WeaponAspectCatalog.is_original(aid):
			aspect_ranks[aid] = WeaponAspectCatalog.MIN_RANK
		else:
			aspect_ranks[aid] = clampi(int(raw_aspect_ranks.get(aid, WeaponAspectCatalog.MIN_RANK)), WeaponAspectCatalog.MIN_RANK, WeaponAspectCatalog.MAX_RANK)
	if payload.has("unlocked_keepsakes"):
		var restored_ks: Array[String] = []
		for id in payload.unlocked_keepsakes:
			var ks_id := str(id)
			if KeepsakeCatalog.is_valid(ks_id) and not restored_ks.has(ks_id):
				restored_ks.append(ks_id)
		if not restored_ks.has(KeepsakeCatalog.DEFAULT_KEEPSAKE_ID):
			restored_ks.insert(0, KeepsakeCatalog.DEFAULT_KEEPSAKE_ID)
		unlocked_keepsakes = restored_ks
	else:
		unlocked_keepsakes = [KeepsakeCatalog.DEFAULT_KEEPSAKE_ID]
	var raw_eq_ks := str(payload.get("equipped_keepsake", KeepsakeCatalog.DEFAULT_KEEPSAKE_ID))
	equipped_keepsake = raw_eq_ks if unlocked_keepsakes.has(raw_eq_ks) else KeepsakeCatalog.DEFAULT_KEEPSAKE_ID
	var raw_ks_clears: Variant = payload.get("keepsake_clears", {})
	keepsake_clears = {}
	for id in KeepsakeCatalog.IDS:
		keepsake_clears[id] = maxi(0, int((raw_ks_clears as Dictionary).get(id, 0))) if raw_ks_clears is Dictionary else 0
	keepsake_stats = _default_keepsake_stats()
	var raw_ks_stats: Variant = payload.get("keepsake_stats", {})
	if raw_ks_stats is Dictionary:
		var ks_dict := raw_ks_stats as Dictionary
		var raw_enc: Variant = ks_dict.get("realm_encounters", {})
		if raw_enc is Dictionary:
			for k in ["0", "1", "2", "3"]:
				keepsake_stats["realm_encounters"][k] = maxi(0, int((raw_enc as Dictionary).get(k, 0)))
		keepsake_stats["rift_entries"] = maxi(0, int(ks_dict.get("rift_entries", 0)))
		keepsake_stats["flawless_clears"] = maxi(0, int(ks_dict.get("flawless_clears", 0)))
		keepsake_stats["deaths"] = maxi(0, int(ks_dict.get("deaths", 0)))
		keepsake_stats["climax_reached"] = bool(ks_dict.get("climax_reached", false))
		keepsake_stats["dedup_run_id"] = str(ks_dict.get("dedup_run_id", ""))
		var restored_rooms: Array[String] = []
		var raw_drooms: Variant = ks_dict.get("dedup_clear_rooms", [])
		if raw_drooms is Array:
			for rk in raw_drooms:
				var s_rk := str(rk)
				if not s_rk.is_empty() and not restored_rooms.has(s_rk):
					restored_rooms.append(s_rk)
		keepsake_stats["dedup_clear_rooms"] = restored_rooms
		var restored_floors: Array[int] = []
		var raw_dfloors: Variant = ks_dict.get("dedup_encounter_floors", [])
		if raw_dfloors is Array:
			for fl in raw_dfloors:
				var fi := int(fl)
				if fi >= 0 and fi <= 3 and not restored_floors.has(fi):
					restored_floors.append(fi)
		keepsake_stats["dedup_encounter_floors"] = restored_floors
	selected_heat_ranks = EdictCatalog.sanitize_ranks(payload.get("selected_heat_ranks", {}))
	heat_bounties = EdictCatalog.sanitize_bounties(payload.get("heat_bounties", {}))
	settled_runs.assign(payload.settled_runs)
	history = payload.get("history",{"run_count":0,"last_depth":0,"death_cause":""}).duplicate()
	discovered_boons.assign(payload.get("discovered_boons",[]))
	var archive: Dictionary = payload.get("archive",{})
	visited_realms.assign(archive.get("visited_realms",[]))
	defeated_realms.assign(archive.get("defeated_realms",[]))
	introduced_realms.assign(archive.get("introduced_realms",[]))
	reconciled = archive.get("reconciled",false)
	var inferred_opening := int(history.run_count) > 0 or not settled_runs.is_empty() or not visited_realms.is_empty()
	opening_completed = bool(payload["opening_completed"]) if payload.has("opening_completed") else inferred_opening
	active_run = payload.get("active_run",{}).duplicate(true)
	if not active_run.is_empty():
		if not active_run.has("room_schema"):
			# Legacy v1 checkpoints encoded the boss room at slot 2 before the rest
			# sanctuary and multi-door branch rooms existed; migrate boss checkpoints to slot 5.
			if int(active_run.get("floor_index",0)) < 4 and int(active_run.get("room_index",0)) == 2:
				active_run["room_index"] = 5
				if active_run.get("selections") is Array:
					for entry in active_run.selections:
						if entry is Dictionary and int(entry.get("room",0)) == 2:
							entry["room"] = 5
				active_run["room_schema"] = ACTIVE_RUN_ROOM_SCHEMA
		elif int(active_run.get("room_schema",0)) == 2:
			# Legacy v2 checkpoints encoded 4-room floors (rest=2, boss=3); map to 6-room slots (rest=4, boss=5).
			if int(active_run.get("floor_index",0)) < 4:
				var old_room := int(active_run.get("room_index",0))
				if old_room == 2:
					active_run["room_index"] = 4
				elif old_room == 3:
					active_run["room_index"] = 5
				if active_run.get("selections") is Array:
					for entry in active_run.selections:
						if entry is Dictionary:
							var sel_room := int(entry.get("room",0))
							if sel_room == 2:
								entry["room"] = 4
							elif sel_room == 3:
								entry["room"] = 5
			active_run["room_schema"] = ACTIVE_RUN_ROOM_SCHEMA
	active_run_id = str(active_run.get("run_id","")) if not active_run.is_empty() else ""
	if not active_run.is_empty():
		if active_run.has("defiance_used_count"):
			defiance_used_count = clampi(int(active_run.get("defiance_used_count", 0)), 0, 3)
		else:
			defiance_used_count = 1 if bool(active_run.get("defiance_consumed", false)) else 0
		var max_charges := defiance_charges_max()
		defiance_consumed = (defiance_used_count >= max_charges) if max_charges > 0 else bool(active_run.get("defiance_consumed", false))
		anchor_watch_used = bool(active_run.get("anchor_watch_used", false))
	else:
		defiance_used_count = 0
		defiance_consumed = false
		stubborn_ember_used_in_room = false
		anchor_watch_used = false
		_current_room_key = ""

func _checksum(payload: Dictionary) -> String:
	var normalized: Variant = JSON.parse_string(JSON.stringify(payload,"",true))
	return ("MindFreak.Meta.v1:"+JSON.stringify(normalized,"",true)).sha256_text()

func _read_payload(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>2000000:
		return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return {}
	var parsed: Variant = parser.data
	if not parsed is Dictionary or not parsed.get("payload") is Dictionary or not parsed.get("checksum") is String:
		return {}
	var data: Dictionary = parsed.payload
	if parsed.checksum!=_checksum(data):
		return {}
	var save_version := LEGACY_VERSION
	if data.has("version"):
		if not _valid_integer(data.get("version"), LEGACY_VERSION, VERSION):
			return {}
		save_version = int(data.get("version"))
	if not _valid_integer(data.get("will_shards"),0,1000000000) or not _valid_integer(data.get("reality_anchors"),0,1000000000):
		return {}
	if not data.get("settled_runs") is Array:
		return {}
	if save_version == LEGACY_VERSION:
		if not data.get("levels") is Dictionary:
			return {}
		if data.levels.size()!=LEGACY_IDS.size():
			return {}
		for id in LEGACY_IDS:
			if not _valid_integer(data.levels.get(id),0,LEGACY_MAX_LEVEL[id]):
				return {}
		if int(data.levels.defiance)+int(data.levels.first_edge)>int(data.levels.keepsake_slots):
			return {}
	else:
		var raw_sides: Variant = data.get("mirror_sides")
		var raw_ranks: Variant = data.get("mirror_ranks")
		if not raw_sides is Dictionary or not raw_ranks is Dictionary:
			return {}
		if (raw_sides as Dictionary).size() != MIRROR_ROW_IDS.size():
			return {}
		for row_id in MIRROR_ROW_IDS:
			var side_v: Variant = (raw_sides as Dictionary).get(row_id)
			if not side_v is String or (str(side_v) != "A" and str(side_v) != "B"):
				return {}
		if (raw_ranks as Dictionary).size() != MIRROR_NODES.size():
			return {}
		for node_id in MIRROR_NODES:
			var spec: Dictionary = MIRROR_NODES[node_id]
			if not _valid_integer((raw_ranks as Dictionary).get(node_id), 0, int(spec["max_rank"])):
				return {}
		if data.has("pride_mirror_b_seen"):
			var raw_seen: Variant = data.get("pride_mirror_b_seen")
			if not raw_seen is Array or (raw_seen as Array).size() > MIRROR_ROW_IDS.size():
				return {}
			var seen_rows := {}
			for item in raw_seen:
				if not item is String or not MIRROR_ROWS.has(str(item)) or seen_rows.has(str(item)):
					return {}
				seen_rows[str(item)] = true
	if data.has("history"):
		if not data.history is Dictionary or not _valid_integer(data.history.get("run_count"),0,1000000000) or not _valid_integer(data.history.get("last_depth"),0,5):
			return {}
		if not data.history.get("death_cause") is String or data.history.death_cause.length()>128:
			return {}
	if data.has("discovered_boons"):
		if not data.discovered_boons is Array or data.discovered_boons.size()>256:
			return {}
		var known := {}
		for id in data.discovered_boons:
			if not id is String or id.is_empty() or id.length()>128 or known.has(id):
				return {}
			known[id] = true
	if data.has("archive"):
		if not data.archive is Dictionary or not data.archive.get("reconciled") is bool:
			return {}
		for field in ["visited_realms","defeated_realms","introduced_realms"]:
			# A save written before a field existed simply does not carry it. Reading
			# it as corruption would have thrown away every older profile, so a
			# missing field means "empty list", not "damaged file".
			if not data.archive.has(field):
				continue
			var values: Variant = data.archive.get(field)
			if not values is Array or values.size()>4:
				return {}
			var seen_realms := {}
			for realm in values:
				if not _valid_integer(realm,0,3) or seen_realms.has(realm):
					return {}
				seen_realms[realm] = true
		for realm in data.archive.defeated_realms:
			if not data.archive.visited_realms.has(realm):
				return {}
	var seen := {}
	for id in data.settled_runs:
		if not id is String or id.is_empty() or id.length()>128 or seen.has(id):
			return {}
		seen[id] = true
	if data.has("opening_completed") and not data.opening_completed is bool:
		return {}
	if data.has("active_run"):
		if not data.active_run is Dictionary:
			return {}
		var legacy_rooms: bool = not (data.active_run as Dictionary).has("room_schema")
		if not data.active_run.is_empty() and not _valid_active_run(data.active_run,seen,legacy_rooms,true):
			return {}
	var effective_unlocked := {WeaponCatalog.DEFAULT_WEAPON_ID: true}
	if data.has("unlocked_weapons"):
		var raw_unlocked: Variant = data.get("unlocked_weapons")
		if not raw_unlocked is Array or raw_unlocked.is_empty() or raw_unlocked.size() > WeaponCatalog.IDS.size():
			return {}
		effective_unlocked = {}
		for id in raw_unlocked:
			if not id is String or not WeaponCatalog.is_valid(id) or effective_unlocked.has(id):
				return {}
			effective_unlocked[id] = true
		if not effective_unlocked.has(WeaponCatalog.DEFAULT_WEAPON_ID):
			return {}
	if data.has("equipped_weapon"):
		var raw_equipped: Variant = data.get("equipped_weapon")
		if not raw_equipped is String or not WeaponCatalog.is_valid(raw_equipped) or not effective_unlocked.has(raw_equipped):
			return {}
	if data.has("weapon_levels"):
		var raw_levels: Variant = data.get("weapon_levels")
		if not raw_levels is Dictionary or raw_levels.size() > WeaponCatalog.IDS.size():
			return {}
		for id in raw_levels:
			if not id is String or not WeaponCatalog.is_valid(id) or not effective_unlocked.has(id):
				return {}
			if not _valid_integer(raw_levels[id], WeaponCatalog.MIN_LEVEL, WeaponCatalog.MAX_LEVEL):
				return {}
	var effective_unlocked_aspects := {}
	for def_aid in WeaponAspectCatalog.default_unlocked_ids():
		effective_unlocked_aspects[def_aid] = true
	if data.has("unlocked_aspects"):
		var raw_ua: Variant = data.get("unlocked_aspects")
		if not raw_ua is Array or raw_ua.size() > WeaponAspectCatalog.all_ids().size():
			return {}
		var seen_ua := {}
		for item in raw_ua:
			if not item is String or not WeaponAspectCatalog.is_valid(item) or seen_ua.has(item):
				return {}
			var owner_wid := WeaponAspectCatalog.weapon_of(item)
			if not WeaponAspectCatalog.is_original(item) and not effective_unlocked.has(owner_wid):
				return {}
			seen_ua[item] = true
			effective_unlocked_aspects[item] = true
	if data.has("equipped_aspects"):
		var raw_ea: Variant = data.get("equipped_aspects")
		if not raw_ea is Dictionary or raw_ea.size() > WeaponCatalog.IDS.size():
			return {}
		for wid in raw_ea:
			if not wid is String or not WeaponCatalog.is_valid(wid):
				return {}
			var aid_v: Variant = (raw_ea as Dictionary)[wid]
			if not aid_v is String or not WeaponAspectCatalog.belongs_to_weapon(wid, aid_v) or not effective_unlocked_aspects.has(aid_v):
				return {}
	if data.has("aspect_ranks"):
		var raw_ar: Variant = data.get("aspect_ranks")
		if not raw_ar is Dictionary or raw_ar.size() > WeaponAspectCatalog.all_ids().size():
			return {}
		for aid in raw_ar:
			if not aid is String or not WeaponAspectCatalog.is_valid(aid) or not effective_unlocked_aspects.has(aid):
				return {}
			var max_r := WeaponAspectCatalog.MIN_RANK if WeaponAspectCatalog.is_original(aid) else WeaponAspectCatalog.MAX_RANK
			if not _valid_integer((raw_ar as Dictionary)[aid], WeaponAspectCatalog.MIN_RANK, max_r):
				return {}
	var effective_unlocked_ks := {KeepsakeCatalog.DEFAULT_KEEPSAKE_ID: true}
	if data.has("unlocked_keepsakes"):
		var raw_uks: Variant = data.get("unlocked_keepsakes")
		if not raw_uks is Array or raw_uks.is_empty() or raw_uks.size() > KeepsakeCatalog.IDS.size():
			return {}
		effective_unlocked_ks = {}
		for id in raw_uks:
			if not id is String or not KeepsakeCatalog.is_valid(id) or effective_unlocked_ks.has(id):
				return {}
			effective_unlocked_ks[id] = true
		if not effective_unlocked_ks.has(KeepsakeCatalog.DEFAULT_KEEPSAKE_ID):
			return {}
	if data.has("equipped_keepsake"):
		var raw_eqks: Variant = data.get("equipped_keepsake")
		if not raw_eqks is String or not KeepsakeCatalog.is_valid(raw_eqks) or not effective_unlocked_ks.has(raw_eqks):
			return {}
	if data.has("keepsake_clears"):
		var raw_kc: Variant = data.get("keepsake_clears")
		if not raw_kc is Dictionary or raw_kc.size() > KeepsakeCatalog.IDS.size():
			return {}
		for id in raw_kc:
			if not id is String or not KeepsakeCatalog.is_valid(id):
				return {}
			if not _valid_integer(raw_kc[id], 0, 1000000):
				return {}
	if data.has("keepsake_stats"):
		var raw_ks: Variant = data.get("keepsake_stats")
		if not raw_ks is Dictionary or raw_ks.size() > 12:
			return {}
		if raw_ks.has("realm_encounters"):
			var raw_enc: Variant = raw_ks.get("realm_encounters")
			if not raw_enc is Dictionary or (raw_enc as Dictionary).size() > 4:
				return {}
			for rk in raw_enc:
				if not rk is String or not ["0", "1", "2", "3"].has(str(rk)):
					return {}
				if not _valid_integer((raw_enc as Dictionary)[rk], 0, 1000000):
					return {}
		for int_key in ["rift_entries", "flawless_clears", "deaths"]:
			if raw_ks.has(int_key) and not _valid_integer(raw_ks.get(int_key), 0, 1000000):
				return {}
		if raw_ks.has("climax_reached") and not raw_ks.get("climax_reached") is bool:
			return {}
		if raw_ks.has("dedup_run_id"):
			var drid: Variant = raw_ks.get("dedup_run_id")
			if not drid is String or (drid as String).length() > 128:
				return {}
		if raw_ks.has("dedup_clear_rooms"):
			var drooms: Variant = raw_ks.get("dedup_clear_rooms")
			if not drooms is Array or (drooms as Array).size() > 64:
				return {}
			for rk in drooms:
				if not rk is String or (rk as String).is_empty() or (rk as String).length() > 32:
					return {}
		if raw_ks.has("dedup_encounter_floors"):
			var dfloors: Variant = raw_ks.get("dedup_encounter_floors")
			if not dfloors is Array or (dfloors as Array).size() > 4:
				return {}
			for fl in dfloors:
				if not _valid_integer(fl, 0, 3):
					return {}
	if data.has("selected_heat_ranks"):
		var raw_hr: Variant = data.get("selected_heat_ranks")
		if not raw_hr is Dictionary or (raw_hr as Dictionary).size() > EdictCatalog.ORDER.size():
			return {}
		for eid in raw_hr:
			if not eid is String or not EdictCatalog.is_valid_edict(eid):
				return {}
			if not _valid_integer((raw_hr as Dictionary)[eid], 0, EdictCatalog.max_rank(eid)):
				return {}
	if data.has("heat_bounties"):
		var raw_hb: Variant = data.get("heat_bounties")
		if not raw_hb is Dictionary or (raw_hb as Dictionary).size() > WeaponCatalog.IDS.size():
			return {}
		for wid in raw_hb:
			if not wid is String or not WeaponCatalog.is_valid(wid):
				return {}
			var wt: Variant = (raw_hb as Dictionary)[wid]
			if not wt is Dictionary or (wt as Dictionary).size() > EdictCatalog.MAX_BOUNTY_TIER:
				return {}
			for tk in wt:
				if not tk is String or not str(tk).is_valid_int():
					return {}
				var t_val := int(str(tk))
				if t_val < 1 or t_val > EdictCatalog.MAX_BOUNTY_TIER or str(t_val) != str(tk):
					return {}
				var slots_v: Variant = (wt as Dictionary)[tk]
				if not slots_v is Array or (slots_v as Array).size() > EdictCatalog.BOSS_SLOTS.size():
					return {}
				var seen_slots := {}
				for sl in slots_v:
					if not sl is String or not EdictCatalog.is_valid_boss_slot(sl) or seen_slots.has(sl):
						return {}
					seen_slots[sl] = true
	if save_version == LEGACY_VERSION:
		return _migrate_v1_payload(data)
	return data

func _migrate_v1_payload(legacy: Dictionary) -> Dictionary:
	var migrated := legacy.duplicate(true)
	var old_levels: Dictionary = legacy.get("levels", {})
	var new_sides := {}
	for row_id in MIRROR_ROW_IDS:
		new_sides[row_id] = "A"
	var new_ranks := {}
	for node_id in MIRROR_NODES:
		new_ranks[node_id] = 0
	for legacy_id in ["first_edge", "resolve", "defiance", "reflex", "focus", "reroll"]:
		var spec: Dictionary = MIRROR_NODES[legacy_id]
		new_ranks[legacy_id] = clampi(int(old_levels.get(legacy_id, 0)), 0, int(spec["max_rank"]))
	var old_keepsakes := clampi(int(old_levels.get("keepsake_slots", 0)), 0, LEGACY_MAX_LEVEL["keepsake_slots"])
	# v1 pricing was ANCHOR_COST["keepsake_slots"] * (level + 1): Lv1=3, Lv2=6 (total 9).
	var anchor_refund := LEGACY_KEEPSAKE_ANCHOR_REFUND * old_keepsakes * (old_keepsakes + 1) / 2
	migrated["version"] = VERSION
	migrated["reality_anchors"] = mini(1000000000, int(legacy.get("reality_anchors", 0)) + anchor_refund)
	migrated["mirror_sides"] = new_sides
	migrated["mirror_ranks"] = new_ranks
	migrated["pride_mirror_b_seen"] = []
	migrated.erase("levels")
	migrated["_migrated_from_v1"] = true
	migrated["_migration_anchor_refund"] = anchor_refund
	return migrated

func _valid_integer(value: Variant,low: int,high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)==floor(float(value)) and value>=low and value<=high

## Strict room-start snapshot schema. A checkpoint is a replayable claim on the
## wallet, so every field that can pay out or skip a room must be well formed
## before it is trusted; a settled run id can never be resumed and paid again.
func _valid_active_run(run: Dictionary,settled: Dictionary,legacy_rooms := false,allow_legacy_schema := false) -> bool:
	var id: Variant = run.get("run_id")
	if not id is String or id.is_empty() or id.length() > 128 or settled.has(id):
		return false
	var min_schema := 2 if allow_legacy_schema else ACTIVE_RUN_ROOM_SCHEMA
	if run.has("room_schema") and not _valid_integer(run.get("room_schema"),min_schema,ACTIVE_RUN_ROOM_SCHEMA):
		return false
	if run.has("run_seed") and not _valid_integer(run.run_seed,0,9007199254740992):
		return false
	var order_value: Variant = run.get("order")
	if not order_value is Array or order_value.size() != 4:
		return false
	var order_seen := {}
	for realm in order_value:
		if not _valid_integer(realm,0,3) or order_seen.has(int(realm)):
			return false
		order_seen[int(realm)] = true
	var effective_schema := 1 if legacy_rooms else int(run.get("room_schema",ACTIVE_RUN_ROOM_SCHEMA))
	var max_room := 2 if effective_schema == 1 else (3 if effective_schema == 2 else 5)
	var boss_slot := max_room
	var rest_slot := -1 if effective_schema == 1 else (2 if effective_schema == 2 else 4)
	if not _valid_integer(run.get("floor_index"),0,4) or not _valid_integer(run.get("room_index"),0,max_room):
		return false
	var floor_value := int(run.floor_index)
	var room_value := int(run.room_index)
	var realm_sets := {}
	for field in ["defeated","deprivations","shards"]:
		var values: Variant = run.get(field)
		if not values is Array or values.size() > 4:
			return false
		var realm_seen := {}
		for realm in values:
			if not _valid_integer(realm,0,3) or realm_seen.has(int(realm)):
				return false
			realm_seen[int(realm)] = true
		realm_sets[field] = realm_seen
	# Every defeated realm must carry its corresponding deprivation.
	for realm in realm_sets["defeated"]:
		if not realm_sets["deprivations"].has(realm):
			return false
	if floor_value == 4:
		if room_value != 0 or run.defeated.size() != 4 or run.shards.size() != 4:
			return false
	# Current-schema checkpoints at or above slot 2 must carry room_schema
	# explicitly so a reload never misclassifies them as legacy v1.
	if not legacy_rooms and room_value >= 2 and not run.has("room_schema"):
		return false
	# A run cannot resume inside the sanctuary once Sloth has been deprived:
	# that room no longer exists in the realm flow.
	if not legacy_rooms and rest_slot >= 0 and room_value == rest_slot and (realm_sets["deprivations"].has(0) or realm_sets["defeated"].has(0)):
		return false
	if run.defeated.size() > floor_value + (1 if room_value == boss_slot else 0):
		return false
	var boon_ids: Variant = run.get("boon_ids")
	if not boon_ids is Array or boon_ids.size() > 128:
		return false
	var known_boons := {}
	var core_slots := {}
	for boon_id in boon_ids:
		if not boon_id is String or boon_id.is_empty() or known_boons.has(boon_id):
			return false
		known_boons[boon_id] = true
		var card := _boon_by_id(boon_id)
		if card == null:
			return false
		if card.core:
			if core_slots.has(card.slot):
				return false
			core_slots[card.slot] = true
	var hp_value: Variant = run.get("hp")
	if not (hp_value is int or hp_value is float) or not is_finite(float(hp_value)) or float(hp_value) <= 0.0:
		return false
	if not _valid_integer(run.get("rerolls"),0,10):
		return false
	if not _valid_integer(run.get("earned_will"),0,1000000000) or not _valid_integer(run.get("earned_anchors"),0,1000000000):
		return false
	if run.has("mind_dust") and not _valid_integer(run.get("mind_dust"),0,1000000000):
		return false
	if run.has("boon_levels"):
		var raw_levels: Variant = run.get("boon_levels")
		if not raw_levels is Dictionary or raw_levels.size() > 128:
			return false
		for key in raw_levels:
			if not key is String or not known_boons.has(key):
				return false
			if not _valid_integer(raw_levels[key],1,99):
				return false
	if run.has("boon_rarities"):
		var raw_rarities: Variant = run.get("boon_rarities")
		if not raw_rarities is Dictionary or raw_rarities.size() > 128:
			return false
		for key in raw_rarities:
			if not key is String or not known_boons.has(key):
				return false
			if not _valid_integer(raw_rarities[key],0,4):
				return false
	if not run.get("entry_reward_claimed") is bool or not run.get("defiance_consumed") is bool:
		return false
	if run.has("defiance_used_count") and not _valid_integer(run.get("defiance_used_count"),0,3):
		return false
	if run.has("door_rerolls") and not _valid_integer(run.get("door_rerolls"),0,10):
		return false
	if run.has("room_door_reroll_count") and not _valid_integer(run.get("room_door_reroll_count"),0,32):
		return false
	if run.has("shop_reroll_count") and not _valid_integer(run.get("shop_reroll_count"),0,32):
		return false
	if run.has("fragment_state"):
		if not run.fragment_state is Dictionary or run.fragment_state.size() > 16:
			return false
		for key in run.fragment_state:
			var value: Variant = run.fragment_state[key]
			if not key is String or key.length() > 32 or not (value is int or value is float) or not is_finite(float(value)):
				return false
	if run.has("selections"):
		if not run.selections is Array or run.selections.size() > 256:
			return false
		for entry in run.selections:
			if not entry is Dictionary:
				return false
			if not _valid_integer(entry.get("floor"),0,5) or not _valid_integer(entry.get("room"),0,max_room):
				return false
			if not legacy_rooms and int(entry.get("room")) >= 2 and not run.has("room_schema"):
				return false
			if not _valid_integer(entry.get("realm"),0,3) or not entry.get("boon_id") is String:
				return false
	var sloth_lost: bool = realm_sets["deprivations"].has(0) or realm_sets["defeated"].has(0)
	if run.has("room_type"):
		var rt: Variant = run.get("room_type")
		if not rt is String or not VALID_ROOM_TYPES.has(rt):
			return false
		if floor_value == 4 and rt != "combat":
			return false
		if floor_value < 4:
			if rest_slot >= 0 and room_value == rest_slot and rt != "rest":
				return false
			if room_value == boss_slot and rt != "boss":
				return false
			if room_value != rest_slot and rt == "rest":
				return false
			if room_value != boss_slot and rt == "boss":
				return false
			if room_value <= 1 and rt != "combat" and rt != "rift":
				return false
	if run.has("room_reward") and not _valid_integer(run.get("room_reward"),-1,10):
		return false
	if run.has("is_miniboss"):
		if not run.get("is_miniboss") is bool:
			return false
		if bool(run.get("is_miniboss")):
			if floor_value == 4 or room_value <= 1 or room_value == rest_slot or room_value == boss_slot:
				return false
			var current_rt := str(run.get("room_type","combat"))
			if current_rt == "shop" or current_rt == "rift":
				return false
	if run.has("bonus_max_health"):
		var bmh: Variant = run.get("bonus_max_health")
		if not (bmh is int or bmh is float) or not is_finite(float(bmh)) or float(bmh) < 0.0 or float(bmh) > 5000.0:
			return false
	if run.has("floor_shop_visited") and not run.get("floor_shop_visited") is bool:
		return false
	if run.has("shop_purchased_slots"):
		var raw_slots: Variant = run.get("shop_purchased_slots")
		if not raw_slots is Array or raw_slots.size() > 3:
			return false
		var seen_slots := {}
		for slot_v in raw_slots:
			if not _valid_integer(slot_v, 0, 2):
				return false
			var slot_idx := int(slot_v)
			if seen_slots.has(slot_idx):
				return false
			seen_slots[slot_idx] = true
	if run.has("floor_pride_offered") and not run.get("floor_pride_offered") is bool:
		return false
	if run.has("floors_since_pride_offer") and not _valid_integer(run.get("floors_since_pride_offer"),0,16):
		return false
	if run.has("floor_rift_spawned") and not run.get("floor_rift_spawned") is bool:
		return false
	if run.has("rift_advance_on_exit") and not run.get("rift_advance_on_exit") is bool:
		return false
	if run.has("rift_reward_claimed") and not run.get("rift_reward_claimed") is bool:
		return false
	if run.has("rift_reroll_count") and not _valid_integer(run.get("rift_reroll_count"),0,32):
		return false
	if run.has("rift_state") and not RiftManager.is_valid_state(run.get("rift_state")):
		return false
	if run.has("active_hammers") and not WeaponHammerCatalog.is_valid_active_hammers(run.get("active_hammers")):
		return false
	if run.has("floor_hammer_offered") and not run.get("floor_hammer_offered") is bool:
		return false
	if run.has("hammers_offered_floor_band"):
		var raw_bands: Variant = run.get("hammers_offered_floor_band")
		if not raw_bands is Dictionary or (raw_bands as Dictionary).size() > 2:
			return false
		for band_k in (raw_bands as Dictionary):
			if not band_k is String or (str(band_k) != "band_1_2" and str(band_k) != "band_3_4"):
				return false
			if not (raw_bands as Dictionary)[band_k] is bool:
				return false
	if run.has("pending_doors"):
		var raw_doors: Variant = run.get("pending_doors")
		if not raw_doors is Array or raw_doors.size() > 4:
			return false
		if floor_value == 4 and not raw_doors.is_empty():
			return false
		var seen_door_rewards := {}
		for door in raw_doors:
			if not door is Dictionary:
				return false
			if door.has("index") and not _valid_integer(door.get("index"),0,3):
				return false
			if not _valid_integer(door.get("room_index",0),0,max_room):
				return false
			var drt: Variant = door.get("room_type","")
			if not drt is String or not VALID_DOOR_ROOM_TYPES.has(drt):
				return false
			if sloth_lost and (drt == "rest" or (rest_slot >= 0 and int(door.get("room_index",0)) == rest_slot)):
				return false
			if not _valid_integer(door.get("reward_type",-1),-1,10):
				return false
			var drw := int(door.get("reward_type",-1))
			if drw >= 0:
				if seen_door_rewards.has(drw):
					return false
				seen_door_rewards[drw] = true
			if not door.get("is_miniboss",false) is bool:
				return false
			if door.has("label"):
				var lbl: Variant = door.get("label")
				if not lbl is String or (lbl as String).length() > 64:
					return false
			if door.has("keepsake_guaranteed"):
				var kg: Variant = door.get("keepsake_guaranteed")
				if not kg is String or (not (kg as String).is_empty() and not KeepsakeCatalog.is_valid(str(kg))):
					return false
			if door.has("entry_side") and not _valid_integer(door.get("entry_side"), 0, 1):
				return false
			if door.has("boss_direct_bonus") and not door.get("boss_direct_bonus") is bool:
				return false
	if run.has("boss_entry_side") and not _valid_integer(run.get("boss_entry_side"), 0, 1):
		return false
	if run.has("boss_direct_upgrade_pending") and not run.get("boss_direct_upgrade_pending") is bool:
		return false
	if run.has("run_keepsake_id"):
		var rkid: Variant = run.get("run_keepsake_id")
		if not rkid is String or (not (rkid as String).is_empty() and not KeepsakeCatalog.is_valid(str(rkid))):
			return false
	if run.has("used_keepsake_guarantees"):
		var raw_ug: Variant = run.get("used_keepsake_guarantees")
		if not raw_ug is Array or (raw_ug as Array).size() > KeepsakeCatalog.IDS.size():
			return false
		var seen_ug := {}
		for gid in raw_ug:
			if not gid is String or not KeepsakeCatalog.is_valid(str(gid)) or seen_ug.has(str(gid)):
				return false
			seen_ug[str(gid)] = true
	if run.has("pride_emblem_first_door_used") and not run.get("pride_emblem_first_door_used") is bool:
		return false
	if run.has("flawless_pebble_stacks") and not _valid_integer(run.get("flawless_pebble_stacks"), 0, 128):
		return false
	if run.has("boss_keepsake_swapped_floors"):
		var raw_sf: Variant = run.get("boss_keepsake_swapped_floors")
		if not raw_sf is Array or (raw_sf as Array).size() > 4:
			return false
		var seen_sf := {}
		for fl in raw_sf:
			if not _valid_integer(fl, 0, 3) or seen_sf.has(int(fl)):
				return false
			seen_sf[int(fl)] = true
	if run.has("anchor_watch_used") and not run.get("anchor_watch_used") is bool:
		return false
	if run.has("run_edict_ranks"):
		var raw_rer: Variant = run.get("run_edict_ranks")
		if not raw_rer is Dictionary or (raw_rer as Dictionary).size() > EdictCatalog.ORDER.size():
			return false
		for eid in raw_rer:
			if not eid is String or not EdictCatalog.is_valid_edict(eid):
				return false
			if not _valid_integer((raw_rer as Dictionary)[eid], 0, EdictCatalog.max_rank(eid)):
				return false
	if run.has("run_total_heat") and not _valid_integer(run.get("run_total_heat"), 0, EdictCatalog.max_possible_heat()):
		return false
	if run.has("run_extreme_measures_rank") and not _valid_integer(run.get("run_extreme_measures_rank"), 0, EdictCatalog.max_rank("h7")):
		return false
	if run.has("run_weapon_id"):
		var rwid: Variant = run.get("run_weapon_id")
		if not rwid is String or not WeaponCatalog.is_valid(rwid):
			return false
	if run.has("run_bounty_tier") and not _valid_integer(run.get("run_bounty_tier"), 0, EdictCatalog.MAX_BOUNTY_TIER):
		return false
	if run.has("run_floor_timer_remaining"):
		var rft: Variant = run.get("run_floor_timer_remaining")
		if not (rft is int or rft is float) or not is_finite(float(rft)) or float(rft) < -1.0 or float(rft) > 3600.0:
			return false
	if run.has("pending_bounty_claims"):
		var raw_pbc: Variant = run.get("pending_bounty_claims")
		if not raw_pbc is Array or (raw_pbc as Array).size() > 8:
			return false
		for item in raw_pbc:
			if not item is Dictionary:
				return false
			var d := item as Dictionary
			var wid: Variant = d.get("weapon_id")
			var slot: Variant = d.get("boss_slot")
			if not wid is String or not WeaponCatalog.is_valid(wid):
				return false
			if not slot is String or not EdictCatalog.is_valid_boss_slot(slot):
				return false
			if not _valid_integer(d.get("tier"), 1, EdictCatalog.MAX_BOUNTY_TIER):
				return false
			if not _valid_integer(d.get("run_total_heat"), 1, EdictCatalog.max_possible_heat()):
				return false
	return true

func _boon_by_id(id: String) -> BoonData:
	for card in BoonCatalog.all():
		if card.id == id:
			return card
	return null

func load_save() -> bool:
	var path := save_path()
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(path+".bak"):
		load_status = "new"
		return true
	var data := _read_payload(path)
	load_status = "loaded"
	if data.is_empty():
		data = _read_payload(path+".bak")
		load_status = "recovered_backup"
	if data.is_empty():
		_read_only = true
		load_status = "invalid"
		last_error = "存档校验失败；原文件未覆盖"
		return false
	_restore(data)
	_read_only = false
	changed.emit()
	return true

func save() -> bool:
	if _read_only:
		return false
	var path := save_path()
	var absolute := ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())!=OK:
		last_error = "无法创建存档目录"
		return false
	var payload := _payload()
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null:
		last_error = "无法写入临时存档"
		return false
	file.store_string(JSON.stringify({"payload":payload,"checksum":_checksum(payload)},"\t",true))
	file.flush()
	file.close()
	if _read_payload(path+".tmp").is_empty():
		last_error = "临时存档回读失败"
		return false
	if not _read_payload(path).is_empty():
		if DirAccess.copy_absolute(absolute,absolute+".bak")!=OK:
			last_error = "无法保存旧档备份"
			return false
	if DirAccess.rename_absolute(absolute+".tmp",absolute)!=OK:
		last_error = "无法原子替换存档"
		return false
	last_error = ""
	codex_save_pending = false
	return true


## Discovery is durable across runs; failed writes keep new knowledge in memory
## and any later successful save includes it without replaying rewards.
func record_discoveries(cards: Array) -> bool:
	var known := {}
	for authored in BoonCatalog.all():
		known[authored.id] = true
	var added := false
	for card in cards:
		if card is BoonData and known.has(card.id) and not discovered_boons.has(card.id):
			discovered_boons.append(card.id)
			added = true
	if added:
		codex_save_pending = true
		changed.emit()
	return save() if codex_save_pending else true


func archive_snapshot() -> Dictionary:
	return {"visited_realms":visited_realms.duplicate(),"defeated_realms":defeated_realms.duplicate(),"introduced_realms":introduced_realms.duplicate(),"reconciled":reconciled}

## Remembers that a realm's one-time mechanic card has been shown, so the player
## sees the explanation exactly once per save. Returns true when this call was the
## one that recorded it, which lets the caller skip the panel on replays.
func mark_realm_introduced(realm: int) -> bool:
	if realm < 0 or realm > 3 or introduced_realms.has(realm):
		return false
	introduced_realms.append(realm)
	codex_save_pending = true
	changed.emit()
	save()
	return true

## True when this realm has never had its mechanic card shown.
func realm_needs_intro(realm: int) -> bool:
	return realm >= 0 and realm <= 3 and not introduced_realms.has(realm)

## Only the campaign composition root calls this after real progression events.
func record_archive(realm: int = -1,was_defeated := false,was_reconciled := false) -> bool:
	if realm < -1 or realm > 3 or (realm == -1 and not was_reconciled):
		return false
	var added := false
	if realm >= 0 and not visited_realms.has(realm):
		visited_realms.append(realm)
		added = true
	if realm >= 0 and was_defeated and not defeated_realms.has(realm):
		defeated_realms.append(realm)
		added = true
	if was_reconciled and not reconciled:
		reconciled = true
		added = true
	if added:
		var newly_unlocked := _evaluate_keepsake_unlocks()
		codex_save_pending = true
		for id in newly_unlocked:
			keepsake_unlocked.emit(id)
		changed.emit()
	return save() if codex_save_pending else true
