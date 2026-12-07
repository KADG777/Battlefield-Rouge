class_name MetaProgressionStore
extends Node
## Local progression. Rewards arrive from the run controller, never from the UI.
signal changed
signal revived(player: Player)
const SAVE_PATH := "user://meta_progression.json"
const VERSION := 1
const ACTIVE_RUN_ROOM_SCHEMA := 3
const VALID_ROOM_TYPES := ["combat","shop","miniboss","rest","boss","rift"]
const VALID_DOOR_ROOM_TYPES := ["combat","shop","miniboss","rest","boss","rift","next_floor","threshold"]
const IDS := ["resolve","reflex","defiance","focus","reroll","first_edge","keepsake_slots"]
const NAMES := {"resolve":"坚韧心智","reflex":"突触反射","defiance":"不屈意志","focus":"专注容量","reroll":"重构决意","first_edge":"初见锋芒","keepsake_slots":"高阶信物槽"}
const MAX_LEVEL := {"resolve":5,"reflex":3,"defiance":1,"focus":3,"reroll":2,"first_edge":1,"keepsake_slots":2}
const WILL_COST := {"resolve":20,"reflex":30,"defiance":50,"focus":25,"reroll":35,"first_edge":40,"keepsake_slots":0}
const ANCHOR_COST := {"resolve":0,"reflex":0,"defiance":1,"focus":0,"reroll":0,"first_edge":2,"keepsake_slots":3}
var override_path := ""
var will_shards := 0
var reality_anchors := 0
var levels: Dictionary = {}
var unlocked_weapons: Array[String] = [WeaponCatalog.DEFAULT_WEAPON_ID]
var equipped_weapon: String = WeaponCatalog.DEFAULT_WEAPON_ID
var weapon_levels: Dictionary = {WeaponCatalog.DEFAULT_WEAPON_ID: WeaponCatalog.MIN_LEVEL}
var settled_runs: Array[String] = []
var load_status := "new"
var last_error := ""
var defiance_consumed := false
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
	for id in IDS:
		levels[id] = 0
	_reset_weapon_defaults()

func _reset_weapon_defaults() -> void:
	unlocked_weapons = [WeaponCatalog.DEFAULT_WEAPON_ID]
	equipped_weapon = WeaponCatalog.DEFAULT_WEAPON_ID
	weapon_levels = {WeaponCatalog.DEFAULT_WEAPON_ID: WeaponCatalog.MIN_LEVEL}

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

func level(id: String) -> int:
	return int(levels.get(id,0))

func cost(id: String) -> Vector2i:
	if not IDS.has(id):
		return Vector2i.ZERO
	return Vector2i(WILL_COST[id]*(level(id)+1),ANCHOR_COST[id]*(level(id)+1))

func slots_used() -> int:
	return level("defiance")+level("first_edge")

func slots_capacity() -> int:
	return level("keepsake_slots")

func purchase_blocker(id: String) -> String:
	if _read_only:
		return "存档校验失败，原文件已保留"
	if not IDS.has(id):
		return "未知天赋"
	if level(id)>=MAX_LEVEL[id]:
		return "已达最高等级"
	if id in ["defiance","first_edge"] and slots_used()>=slots_capacity():
		return "需要空闲高阶信物槽"
	var price := cost(id)
	if will_shards<price.x or reality_anchors<price.y:
		return "货币不足"
	return ""

func purchase(id: String) -> bool:
	last_error = purchase_blocker(id)
	if not last_error.is_empty():
		return false
	var old := _payload()
	var price := cost(id)
	will_shards -= price.x
	reality_anchors -= price.y
	levels[id] = level(id)+1
	if not save():
		_restore(old)
		return false
	var player := _bound_player.get_ref() as Player if _bound_player != null else null
	if is_instance_valid(player):
		apply_to_player(player)
	changed.emit()
	return true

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
	}

func _restore_weapon_tx(snap: Dictionary) -> void:
	will_shards = int(snap.will_shards)
	reality_anchors = int(snap.reality_anchors)
	unlocked_weapons.assign(snap.unlocked_weapons)
	equipped_weapon = str(snap.equipped_weapon)
	weapon_levels = (snap.weapon_levels as Dictionary).duplicate()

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

func begin_run(run_id: String) -> void:
	if active_run_id == run_id:
		return
	active_run_id = run_id
	defiance_consumed = false
	_bound_player = null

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
	for id in IDS:
		if level(id) > 0:
			return true
	if unlocked_weapons.size() > 1:
		return true
	for id in weapon_levels:
		if int(weapon_levels[id]) > WeaponCatalog.MIN_LEVEL:
			return true
	return false

func has_active_run() -> bool:
	return not active_run.is_empty()

func has_affordable_upgrade() -> bool:
	for id in IDS:
		if purchase_blocker(id).is_empty():
			return true
	return false

func has_affordable_weapon_action() -> bool:
	for id in WeaponCatalog.IDS:
		if unlock_weapon_blocker(id).is_empty() or upgrade_weapon_blocker(id).is_empty():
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
	var prior_run_id := active_run_id
	opening_completed = opening_completed or completes_opening
	if not run_history.is_empty():
		history = run_history.duplicate()
	active_run = snapshot.duplicate(true)
	active_run_id = str(active_run.get("run_id",""))
	defiance_consumed = bool(active_run.get("defiance_consumed",defiance_consumed))
	if not save():
		_restore(old)
		if was_defiance and active_run_id == prior_run_id:
			defiance_consumed = true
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
	for id in IDS:
		levels[id] = 0
	_reset_weapon_defaults()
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
	defiance_consumed = false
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

func maximum_health() -> float:
	return 100.0+10.0*level("resolve")

func starting_rerolls() -> int:
	return 1+level("reroll")

func starting_boon(rng: RandomNumberGenerator) -> BoonData:
	if level("first_edge")==0 or rng==null:
		return null
	var candidates: Array[BoonData] = []
	for card in BoonCatalog.all():
		if card.core and card.rarity==BoonData.Rarity.COMMON and card.prerequisites.is_empty() and card.prerequisite_any.is_empty() and card.required_sins.is_empty():
			candidates.append(card)
	return null if candidates.is_empty() else candidates[rng.randi_range(0,candidates.size()-1)]

func apply_to_player(player: Player) -> void:
	if not is_instance_valid(player):
		return
	_bound_player = weakref(player)
	var hp := player.health.health
	var reflex := level("reflex")
	player.stats.set_modifier(&"meta_talents",{
		Stats.MAX_HEALTH:{"add":10.0*level("resolve")},
		Stats.DASH_RECHARGE:{"mul":[1.0,1.1,1.2,1.25][reflex]},
		Stats.MAGAZINE_SIZE:{"add":float(level("focus"))/8.0},
		Stats.RELOAD_SPEED:{"add":0.1*level("focus")}})
	# Changing MAX_HEALTH normally heals by the delta; room rebinding must not heal.
	player.health.health = minf(hp,player.health.max_health)
	if not player.dash.has_meta("meta_base_capacity"):
		var base_cap := int(player.dash.base_max_charges()) if player.dash.has_method("base_max_charges") else player.dash.max_charges
		player.dash.set_meta("meta_base_capacity", base_cap)
	player.dash.set_max_charges(int(player.dash.get_meta("meta_base_capacity"))+(1 if reflex>=3 else 0))
	player.health.lethal_guard = _prevent_death.bind(player)
	player.equip_weapon(equipped_weapon, get_weapon_level(equipped_weapon))

func _prevent_death(_context: Dictionary,player: Player) -> float:
	if level("defiance") > 0 and not defiance_consumed and not active_run_id.is_empty():
		defiance_consumed = true
		# Defer feedback until Health has restored HP and emitted accurate damage context.
		revived.emit.call_deferred(player)
		return player.health.max_health * 0.4
	if player != null and player.boons != null and player.boons.rift != null and player.boons.rift.consume_extra_defiance():
		player.boons.rift.defiance_triggered.emit.call_deferred(player)
		revived.emit.call_deferred(player)
		return player.health.max_health * 0.4
	return 0.0

func describe(id: String) -> String:
	match id:
		"resolve": return "初始生命上限 %d / 150 · 每级 +10" % maximum_health()
		"reflex": return "冲刺充能速率 +%d%% · 3级充能次数 +1" % [0,10,20,25][level(id)]
		"defiance": return "每局一次抵御致死打击，恢复40%生命；占1槽。深渊坠落除外。"
		"focus": return "弹匣 +%d 发 · 重组速度 +%d%%" % [level(id),level(id)*10]
		"reroll": return "每局重抽额度 %d / 3 次" % starting_rerolls()
		"first_edge": return "新局自带一枚随机基础心魔赐福；占1槽。"
		"keepsake_slots": return "解锁不屈意志 / 初见锋芒，已用 %d / %d 槽" % [slots_used(),slots_capacity()]
	return ""

func _payload() -> Dictionary:
	return {"version":VERSION,"will_shards":will_shards,"reality_anchors":reality_anchors,"levels":levels.duplicate(),"unlocked_weapons":unlocked_weapons.duplicate(),"equipped_weapon":equipped_weapon,"weapon_levels":weapon_levels.duplicate(),"settled_runs":settled_runs.duplicate(),"history":history.duplicate(),"discovered_boons":discovered_boons.duplicate(),"archive":archive_snapshot(),"opening_completed":opening_completed,"active_run":active_run.duplicate(true)}

func _restore(payload: Dictionary) -> void:
	will_shards = int(payload.will_shards)
	reality_anchors = int(payload.reality_anchors)
	levels = payload.levels.duplicate()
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
		defiance_consumed = bool(active_run.get("defiance_consumed",defiance_consumed))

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
	if parsed.checksum!=_checksum(data) or not _valid_integer(data.get("version"),VERSION,VERSION):
		return {}
	if not _valid_integer(data.get("will_shards"),0,1000000000) or not _valid_integer(data.get("reality_anchors"),0,1000000000):
		return {}
	if not data.get("levels") is Dictionary or not data.get("settled_runs") is Array:
		return {}
	if data.levels.size()!=IDS.size():
		return {}
	for id in IDS:
		if not _valid_integer(data.levels.get(id),0,MAX_LEVEL[id]):
			return {}
	if int(data.levels.defiance)+int(data.levels.first_edge)>int(data.levels.keepsake_slots):
		return {}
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
	return data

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
		codex_save_pending = true
		changed.emit()
	return save() if codex_save_pending else true
