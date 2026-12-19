extends Node
## 首领房门差异验收：
## 1) 第 4 战房为补给站时，「直闯首领」跳过休息房 → 击败首领并拾取碎片后额外发一次心智共振升级（Lv+1）；
## 2) 无休息房时两个首领出口不再是同质门：「首领侧门」从竞技场侧翼入场并面向首领；
## 3) 门选项字段与运行时状态经存档快照保留，schema 拒绝非法字段。

const BOSS_SCENES := [
	"res://maps/realms/sloth_boss.tscn",
	"res://maps/realms/fear_boss.tscn",
	"res://maps/realms/wrath_boss.tscn",
	"res://maps/realms/sorrow_boss.tscn",
]
const SLOTH_GUN := preload("res://buffs/resources/sloth/sloth_gun_pulse.tres")

var _checks := 0
var _failures := 0
var _saved_override := ""


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	print("%s %s%s" % ["PASS" if ok else "FAIL", label, "" if detail.is_empty() else " [%s]" % detail])
	if not ok:
		_failures += 1
		push_error("FAIL: " + label)


func _frames(count := 3) -> void:
	for _i in count:
		await get_tree().physics_frame
	await get_tree().process_frame


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	await get_tree().process_frame
	get_tree().current_scene = null
	_saved_override = MetaProgression.override_path
	MetaProgression.override_path = "user://test_boss_door_choices_profile.json"
	MetaProgression.reset_profile()
	RunDirector.randomize_realm_order = false

	await _test_room4_shop_doors()
	await _test_install_stage_uses_side_entry()
	await _test_direct_boss_bonus()
	await _test_direct_boss_bonus_fallback()
	await _test_side_door_entry_all_realms()

	RunDirector.reset_run()
	MetaProgression.override_path = _saved_override
	MetaProgression.load_save()
	for path in ["user://test_boss_door_choices_profile.json", "user://test_boss_door_choices_profile.json.bak"]:
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
	print("BOSS DOOR CHOICES: %s (%d checks, %d failures)" % [
		"ALL PASSED" if _failures == 0 else "FAIL", _checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _enter_room4_shop(deprived_sloth: bool) -> void:
	RunDirector.reset_run()
	RunDirector.begin_run(4104 if not deprived_sloth else 4204, false)
	RunDirector.floor_index = 0
	RunDirector.room_index = RunDirector.ROOM_COMBAT_4
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_SHOP
	RunDirector.current_room_reward = int(DoorRewardMarker.Reward.SHOP)
	RunDirector.floor_shop_visited = true
	RunDirector.pending_doors.clear()
	RunDirector._doors_bound_room = -1
	RunDirector._doors_bound_room_type = ""
	RunDirector._doors_bound_has_rest = true
	RunDirector.defeated.clear()
	RunDirector.deprivations.clear()
	if deprived_sloth:
		RunDirector.defeated.assign([PsycheFragments.SLOTH])
		RunDirector.deprivations.assign([PsycheFragments.SLOTH])


func _find_door(doors: Array[Dictionary], key: String, value: Variant) -> Dictionary:
	for door in doors:
		if door.has(key) and door.get(key) == value:
			return door
	return {}


func _restore_probe(snapshot: Dictionary) -> Node:
	var probe: Node = (load("res://autoload/run_director.gd") as Script).new()
	add_child(probe)
	probe.randomize_realm_order = false
	if not probe.restore_snapshot(snapshot):
		probe.queue_free()
		return null
	return probe


func _test_room4_shop_doors() -> void:
	_enter_room4_shop(false)
	var rest_doors := RunDirector.exit_doors_for_current_room()
	var direct := _find_door(rest_doors, "boss_direct_bonus", true)
	var rest := _find_door(rest_doors, "room_index", RunDirector.ROOM_REST)
	_check("Room 4 shop with rest offers Rest + direct-Boss bonus door",
		rest_doors.size() == 2 and not rest.is_empty() and not direct.is_empty()
		and int(direct.get("room_index", -1)) == RunDirector.ROOM_BOSS
		and str(direct.get("room_type", "")) == RunDirector.ROOM_TYPE_BOSS
		and str(direct.get("label", "")).contains("直闯首领")
		and not direct.has("entry_side"),
		str(rest_doors))
	_check("Rest door carries no boss entry-side override",
		int(rest.get("room_index", -1)) == RunDirector.ROOM_REST and not rest.has("entry_side")
		and not bool(rest.get("boss_direct_bonus", false)))

	# 非商店的第 4 战房仍只有一扇「静息石室」，不出现额外选项。
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_COMBAT
	RunDirector.current_room_reward = 0
	RunDirector.pending_doors.clear()
	RunDirector._doors_bound_room = -1
	RunDirector._doors_bound_room_type = ""
	var normal_doors := RunDirector.exit_doors_for_current_room()
	_check("Regular Room 4 (not shop) still offers a single rest door",
		normal_doors.size() == 1 and int(normal_doors[0].get("room_index", -1)) == RunDirector.ROOM_REST
		and not normal_doors[0].has("boss_direct_bonus") and not normal_doors[0].has("entry_side"),
		str(normal_doors))

	# 商店门字段经快照保存/恢复不丢失。
	_enter_room4_shop(false)
	var saved_doors := RunDirector.exit_doors_for_current_room()
	var restored := _restore_probe(RunDirector._active_run_snapshot())
	_check("Shop door bonus field survives snapshot restore",
		restored != null and restored.exit_doors_for_current_room() == saved_doors,
		"restored=%s" % [str(restored.exit_doors_for_current_room()) if restored != null else "null"])
	if restored != null:
		restored.queue_free()

	# 走「直闯首领」→ 进入首领房记录额外升级待发，并写入检查点。
	var chosen_direct := _find_door(RunDirector.exit_doors_for_current_room(), "boss_direct_bonus", true)
	var advanced := RunDirector.advance_room(chosen_direct)
	var boss_snap := MetaProgression.active_run
	_check("Direct-Boss door arms a pending extra resonance upgrade at Boss entry",
		advanced and RunDirector.room_index == RunDirector.ROOM_BOSS
		and RunDirector.boss_direct_upgrade_pending and RunDirector.boss_entry_side == 0
		and bool(boss_snap.get("boss_direct_upgrade_pending", false))
		and int(boss_snap.get("boss_entry_side", -1)) == 0,
		"advanced=%s room=%d pending=%s side=%d" % [
			str(advanced), RunDirector.room_index, str(RunDirector.boss_direct_upgrade_pending), RunDirector.boss_entry_side])
	var boss_restored := _restore_probe(boss_snap)
	_check("Pending direct-Boss upgrade survives snapshot restore",
		boss_restored != null and boss_restored.boss_direct_upgrade_pending
		and boss_restored.room_index == RunDirector.ROOM_BOSS)
	if boss_restored != null:
		boss_restored.queue_free()

	# 怠惰已击败：无休息房，第 4 战房商店的两个首领门有真实差异。
	_enter_room4_shop(true)
	var side_doors := RunDirector.exit_doors_for_current_room()
	var side := _find_door(side_doors, "entry_side", 1)
	var front := _find_door(side_doors, "room_index", RunDirector.ROOM_BOSS)
	_check("Room 4 shop without rest offers Front + Side Boss doors with distinct entry side",
		side_doors.size() == 2 and not side.is_empty() and not front.is_empty()
		and int(side.get("room_index", -1)) == RunDirector.ROOM_BOSS
		and int(front.get("room_index", -1)) == RunDirector.ROOM_BOSS
		and str(side.get("label", "")).contains("首领侧门")
		and str(side.get("label", "")).contains("侧翼")
		and side != front and not front.has("entry_side")
		and not bool(side.get("boss_direct_bonus", false)),
		str(side_doors))

	# schema 校验：非法 entry_side / 非布尔 bonus 应被拒绝。
	var bad_side_snap := RunDirector._active_run_snapshot()
	bad_side_snap["boss_entry_side"] = 2
	_check("Snapshot schema rejects out-of-range boss_entry_side",
		not MetaProgression.save_active_run(bad_side_snap))
	var bad_door_snap := RunDirector._active_run_snapshot()
	for raw in bad_door_snap.get("pending_doors", []):
		if raw is Dictionary and raw.has("entry_side"):
			raw["entry_side"] = 3
	_check("Snapshot schema rejects invalid door entry_side",
		not MetaProgression.save_active_run(bad_door_snap))

	RunDirector.advance_room(side)
	var side_snap := MetaProgression.active_run
	_check("Side-Boss door enters Boss room on the side flank state",
		RunDirector.room_index == RunDirector.ROOM_BOSS and RunDirector.boss_entry_side == 1
		and not RunDirector.boss_direct_upgrade_pending
		and int(side_snap.get("boss_entry_side", -1)) == 1
		and not bool(side_snap.get("boss_direct_upgrade_pending", true)))
	var side_restored := _restore_probe(side_snap)
	_check("Side entry state survives snapshot restore",
		side_restored != null and side_restored.boss_entry_side == 1
		and not side_restored.boss_direct_upgrade_pending)
	if side_restored != null:
		side_restored.queue_free()


func _test_install_stage_uses_side_entry() -> void:
	# 端到端：导演把 boss_entry_side 传给真正的首领关，玩家从侧翼出生。
	_enter_room4_shop(true)
	var side_doors := RunDirector.exit_doors_for_current_room()
	var side := _find_door(side_doors, "entry_side", 1)
	RunDirector.advance_room(side)
	var err := RunDirector.install_stage(load(BOSS_SCENES[0]) as PackedScene)
	var stage := RunDirector.current_stage as RealmStage
	if stage != null:
		await _frames(5)
	var x_flank := stage.player.position.x if stage != null else 0.0
	_check("RunDirector.install_stage hands the side entry to the boss stage",
		err == OK and stage != null and stage.boss_room and stage.boss_entry_side == 1
		and x_flank >= 2.0,
		"err=%d stage=%s x=%.2f" % [err, str(stage), x_flank])
	if is_instance_valid(stage):
		if stage.player != null:
			stage.player.set_physics_process(false)
		stage.queue_free()
	RunDirector.current_stage = null
	await _frames(2)
	RunDirector.reset_run()


func _test_direct_boss_bonus() -> void:
	RunDirector.reset_run()
	RunDirector.begin_run(4304, false)
	RunDirector.room_index = RunDirector.ROOM_BOSS
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_BOSS
	RunDirector.current_room_reward = -1
	RunDirector.boss_direct_upgrade_pending = true
	RunDirector.boss_entry_side = 0
	RunDirector._checkpoint_active_run()

	var stage := load(BOSS_SCENES[0]).instantiate() as RealmStage
	stage.boss_direct_bonus = true
	stage.configure_run(0, [], [], 100.0, [SLOTH_GUN], {SLOTH_GUN.id: 1})
	RunDirector.current_stage = stage
	stage.resonance_upgraded.connect(RunDirector._resonance_upgraded)
	stage.resonance_fallback_granted.connect(RunDirector._resonance_fallback_granted)
	add_child(stage)
	await _frames(5)

	_check("Direct-Boss bonus waits until the boss is defeated (nothing offered at entry)",
		not is_instance_valid(stage.resonance_selection)
		and not stage.cleared and not stage.exit_ready
		and stage.boss_direct_bonus and RunDirector.boss_direct_upgrade_pending,
		"selection=%s cleared=%s exit_ready=%s flag=%s" % [
			str(stage.resonance_selection), str(stage.cleared), str(stage.exit_ready), str(stage.boss_direct_bonus)])

	# 模拟击败首领并拾取碎片。
	stage.boss_defeated = true
	stage._on_shard_collected(stage.realm)
	await _frames(3)
	var picker := stage.resonance_selection as ResonancePicker
	_check("Collecting the boss shard opens the extra Lv+1 resonance picker",
		is_instance_valid(picker) and picker.level_delta == 1
		and stage.cleared and stage.exit_ready == false
		and str(stage.get("_reward_context")) == "boss_direct_bonus"
		and picker._title.text.contains("直闯首领"),
		"picker=%s cleared=%s ctx=%s exit_ready=%s" % [
			str(picker), str(stage.cleared), str(stage.get("_reward_context")), str(stage.exit_ready)])
	if is_instance_valid(picker):
		picker._choose(SLOTH_GUN)
	await _frames(3)
	_check("Choosing the post-Boss bonus upgrades the boon to Lv.2 and unlocks the boss exit gate",
		stage.player.boons.get_boon_level(SLOTH_GUN.id) == 2
		and not is_instance_valid(stage.resonance_selection)
		and stage.exit_ready and not stage.boss_direct_bonus,
		"lv=%d selection=%s exit_ready=%s flag=%s" % [
			stage.player.boons.get_boon_level(SLOTH_GUN.id), str(stage.resonance_selection),
			str(stage.exit_ready), str(stage.boss_direct_bonus)])
	_check("Claimed direct-Boss bonus clears the pending flag and refreshes the checkpoint",
		not RunDirector.boss_direct_upgrade_pending
		and not bool(MetaProgression.active_run.get("boss_direct_upgrade_pending", true)))
	await _frames(3)
	_check("No second direct-Boss upgrade picker is offered after claiming",
		not is_instance_valid(stage.resonance_selection)
		and stage.player.boons.get_boon_level(SLOTH_GUN.id) == 2)
	if stage.player != null:
		stage.player.set_physics_process(false)
	stage.queue_free()
	RunDirector.current_stage = null
	RunDirector.reset_run()
	await _frames(2)


func _test_direct_boss_bonus_fallback() -> void:
	RunDirector.reset_run()
	RunDirector.begin_run(4310, false)
	RunDirector.room_index = RunDirector.ROOM_BOSS
	RunDirector.current_room_type = RunDirector.ROOM_TYPE_BOSS
	RunDirector.current_room_reward = -1
	RunDirector.boss_direct_upgrade_pending = true
	RunDirector.boss_entry_side = 0
	RunDirector._checkpoint_active_run()
	var dust_before := RunDirector.mind_dust

	var stage := load(BOSS_SCENES[0]).instantiate() as RealmStage
	stage.campaign = true
	stage.boss_direct_bonus = true
	stage.configure_run(0, [], [], 100.0, [])
	RunDirector.current_stage = stage
	stage.resonance_upgraded.connect(RunDirector._resonance_upgraded)
	stage.resonance_fallback_granted.connect(RunDirector._resonance_fallback_granted)
	add_child(stage)
	await _frames(5)

	_check("No-boon direct-Boss fallback also waits for the boss to be defeated",
		not is_instance_valid(stage.resonance_selection)
		and stage.boss_direct_bonus and RunDirector.mind_dust == dust_before
		and not stage.exit_ready)

	stage.boss_defeated = true
	stage._on_shard_collected(stage.realm)
	await _frames(3)
	_check("Direct-Boss bonus with no upgradable boons falls back to dust after the Boss and unlocks the gate",
		not is_instance_valid(stage.resonance_selection)
		and RunDirector.mind_dust > dust_before
		and not RunDirector.boss_direct_upgrade_pending
		and stage.exit_ready
		and not stage.boss_direct_bonus
		and not bool(MetaProgression.active_run.get("boss_direct_upgrade_pending", true)),
		"dust %d->%d pending=%s exit_ready=%s flag=%s" % [
			dust_before, RunDirector.mind_dust, str(RunDirector.boss_direct_upgrade_pending),
			str(stage.exit_ready), str(stage.boss_direct_bonus)])
	if stage.player != null:
		stage.player.set_physics_process(false)
	stage.queue_free()
	RunDirector.current_stage = null
	RunDirector.reset_run()
	await _frames(2)


func _test_side_door_entry_all_realms() -> void:
	# 正门对照：不带 boss_entry_side 时保持原出生点。
	var front_stage := load(BOSS_SCENES[0]).instantiate() as RealmStage
	front_stage.configure_run(0, [], [], 100.0, [])
	add_child(front_stage)
	await _frames(4)
	_check("Front door keeps the realm's original player spawn",
		absf(front_stage.player.position.x) < 0.25 and absf(front_stage.player.position.y) < 1.0,
		"pos=%s" % str(front_stage.player.position))
	if front_stage.player != null:
		front_stage.player.set_physics_process(false)
	front_stage.queue_free()
	await _frames(2)

	for i in BOSS_SCENES.size():
		var stage := load(BOSS_SCENES[i]).instantiate() as RealmStage
		stage.boss_entry_side = 1
		stage.configure_run(0, [], [], 100.0, [])
		add_child(stage)
		await _frames(5)
		var player := stage.player
		var pos := player.position
		var forward := -player.global_basis.z
		forward.y = 0.0
		forward = forward.normalized()
		var boss_point := stage.to_global(Vector3(0.0, pos.y + 1.2, -8.0))
		var to_boss := boss_point - player.global_position
		to_boss.y = 0.0
		to_boss = to_boss.normalized()
		var facing := forward.dot(to_boss)
		_check("Realm %d side door spawns on the side flank facing the boss" % i,
			pos.x >= 2.0 and absf(pos.y) < 1.5 and facing > 0.8,
			"pos=%s facing=%.2f" % [str(pos), facing])
		if stage.player != null:
			stage.player.set_physics_process(false)
		for enemy in stage.enemies:
			if is_instance_valid(enemy):
				enemy.set_physics_process(false)
		stage.queue_free()
		await _frames(2)
