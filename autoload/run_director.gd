extends Node
## Campaign state and composition root. Actors receive values, never this object.
signal changed
signal mind_dust_changed(amount: int, delta: int)
signal realm_completed(realm: int, count: int)
signal heat_bounty_claimed(claim: Dictionary)
signal run_failed(depth: int, cause: StringName)
signal threshold_reached
signal inter_floor_transition(completed_floor: int, next_floor: int)
const REALMS := ["sloth","fear","wrath","sorrow"]
## Optional fixed route for focused Fear diagnostics; ordinary runs use shuffle.
const PLAYTEST_ORDER := [1,0,2,3]
var randomize_realm_order := true
const THRESHOLD := "res://levels/climax/threshold_corridor.tscn"
const KEEPSAKE_CABINET_UI := preload("res://ui/keepsakes/keepsake_cabinet_ui.tscn")
const STASIS_HUB := "res://levels/stasis_hub/stasis_hub.tscn"
const TITLE_ENTRY := "res://ui/game_start.tscn"
var active := false
var completed := false
var run_count := 0
var last_death_depth := 0
var last_death_cause: StringName = &""
var run_seed := 0
var order: Array[int] = []
var floor_index := 0
var room_index := 0
var defeated: Array[int] = []
var deprivations: Array[int] = []
var shards: Array[int] = []
var hp := -1.0
var boons: Array = []
var boon_levels: Dictionary = {}
var boon_rarities: Dictionary = {}
const MAX_HAMMERS_PER_RUN := WeaponHammerCatalog.MAX_HAMMERS_PER_RUN
var active_hammers: Array[String] = []
var floor_hammer_offered := false
var hammers_offered_floor_band: Dictionary = {"band_1_2": false, "band_3_4": false}
var fragment_state: Dictionary = {}
var rerolls := 2
var door_rerolls := 0
var room_door_reroll_count := 0
var shop_reroll_count := 0
var selections: Array[Dictionary] = []
var crown_strength := 0.5
var current_stage: Node
var _transitioning := false
var _dead := false
var _starter_given := false
var _epoch := 0
const KILL_WILL := 5
const ROOM_WILL := 20
const DUST_ROOM_CLEAR := 30
const DUST_ELITE_KILL := 15
const DUST_BOSS_KILL := 80
const DUST_DOOR_REWARD := 100
## Room slots inside one realm floor (5-6 room progression graph).
## Slots 0..3 are combat/branch/shop/reinforcement rooms; slot 4 is the pre-boss
## rest sanctuary (skipped once Sloth is deprived, collapsing 6 rooms to 5);
## slot 5 is the realm boss.
const ROOM_COMBAT_1 := 0
const ROOM_COMBAT_2 := 1
const ROOM_BRANCH := 2
const ROOM_COMBAT_4 := 3
const ROOM_REST := 4
const ROOM_BOSS := 5
const ROOM_TYPE_COMBAT := "combat"
const ROOM_TYPE_SHOP := "shop"
const ROOM_TYPE_MINIBOSS := "miniboss"
const ROOM_TYPE_REST := "rest"
const ROOM_TYPE_BOSS := "boss"
const ROOM_TYPE_RIFT := "rift"
const ROOM_TYPE_NEXT_FLOOR := "next_floor"
const ROOM_TYPE_THRESHOLD := "threshold"
const CORE_GROWTH_REWARDS: Array[int] = [
	DoorRewardMarker.Reward.SLOTH,
	DoorRewardMarker.Reward.FEAR,
	DoorRewardMarker.Reward.WRATH,
	DoorRewardMarker.Reward.SORROW,
	DoorRewardMarker.Reward.RESONANCE,
	DoorRewardMarker.Reward.VITALITY,
	DoorRewardMarker.Reward.MIND_DUST,
]
const UTILITY_GROWTH_REWARDS: Array[int] = [
	DoorRewardMarker.Reward.RESONANCE,
	DoorRewardMarker.Reward.VITALITY,
	DoorRewardMarker.Reward.MIND_DUST,
]
var current_room_type: String = ROOM_TYPE_COMBAT
var current_room_reward: int = -1
var _reward_bound_floor: int = -1
var _reward_bound_room: int = -1
var current_is_miniboss := false
var bonus_max_health := 0.0
var floor_shop_visited := false
var shop_purchased_slots: Array[int] = []
var floor_pride_offered := false
var floors_since_pride_offer := 0
var floor_rift_spawned := false
var rift_advance_on_exit := true
var rift_reward_claimed := false
var rift_reroll_count := 0
var rift_state: Dictionary = {}
var pending_doors: Array[Dictionary] = []
var _doors_bound_floor: int = -1
var _doors_bound_room: int = -1
var _doors_bound_has_rest := true
var _doors_bound_room_type: String = ""
## 走进首领房时的入场侧（0 正面门扉，1 侧翼门「首领侧门」）。
var boss_entry_side := 0
## 「直闯首领」跳过休息房后，击败首领并拾取碎片后发给玩家一次额外心智共振升级。
var boss_direct_upgrade_pending := false
## Active run keepsake tracking (M4-2).
var run_keepsake_id: String = ""
var used_keepsake_guarantees: Array[String] = []
var pride_emblem_first_door_used := false
var flawless_pebble_stacks := 0
var boss_keepsake_swapped_floors: Array[int] = []
var _counted_encounter_floors := {}
## Active run M5-1 Edicts of Perfection snapshot & bounty tracking.
var run_edict_ranks: Dictionary = {}
var run_total_heat: int = 0
var run_extreme_measures_rank: int = 0
var run_weapon_id: String = WeaponCatalog.DEFAULT_WEAPON_ID
var run_bounty_tier: int = 0
var run_floor_timer_remaining: float = -1.0
var run_bounties_claimed_this_run: Array[Dictionary] = []
var pending_bounty_claims: Array[Dictionary] = []
## Optional inter-floor transition hook reserved for M4 keepsake swapping.
var inter_floor_hook: Callable = Callable()
## Depth scaling is a three-axis vector and never depends on realm identity:
## health climbs fastest, damage stays fair, and tempo tightens the enemy
## attack cadence. Only the depth and the lost realms may change it.
const HP_SCALES := [1.20, 1.48, 1.78, 2.05]
const DAMAGE_SCALES := [1.25, 1.50, 1.78, 2.05]
const TEMPO_SCALES := [1.12, 1.24, 1.38, 1.52]
## Dedicated depth curve for the four randomized realm bosses (Depth 0..3).
## Pride (FlawlessDoppelganger) lives in the endgame climax with its own 1.0x
## baseline and must never stack with BOSS_HP_SCALES.
const BOSS_HP_SCALES := [1.40, 2.20, 3.20, 4.50]
const BOSS_DAMAGE_SCALES := [0.85, 0.95, 1.08, 1.22]
const BOSS_TEMPO_SCALES := [1.15, 1.28, 1.42, 1.55]
## Losing Sloth deprives the run of rest: every later room runs faster.
const SLOTH_HASTE := 0.12
var run_id := ""
var earned_will := 0
var earned_anchors := 0
var mind_dust: int = 0
## True once the first room's opening three-card choice has been taken. A
## resumed 0:0 run must never offer that choice again.
var entry_reward_claimed := false
## Set for a resumed room or a fresh departure after the hub debrief.
var suppress_entry_history_voice := false
var _departure_prepared := false
var _settled := false
var _pending_checkpoint: Dictionary = {}
var _rewarded_kills := {}
var _rewarded_rooms := {}
var _rewarded_boss_dust := {}
var _pride_ledger_rooms := {}
var settlement_error := ""
var _save_notice: CanvasLayer
var _save_retry: Button

func _ready() -> void:
	run_count = int(MetaProgression.history.run_count)
	last_death_depth = int(MetaProgression.history.last_depth)
	last_death_cause = StringName(MetaProgression.history.death_cause)
	if not MetaProgression.revived.is_connected(_revived_for_checkpoint):
		MetaProgression.revived.connect(_revived_for_checkpoint)

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func begin_run(value_seed: int = -1, persist_history := true) -> bool:
	# Never discard a failed settlement when the player asks for another run.
	if not run_id.is_empty() and not _settled and (_dead or completed or earned_will>0 or earned_anchors>0):
		if not settle_rewards():
			return false
	if MetaProgression.has_active_run():
		MetaProgression.clear_active_run()
	_pending_checkpoint.clear()
	active = true
	completed = false
	current_stage = null
	run_id = "%d-%d-%d" % [int(Time.get_unix_time_from_system()*1000000),OS.get_process_id(),randi()]
	earned_will = 0
	earned_anchors = 0
	_clear_mind_dust()
	_rewarded_kills.clear()
	_rewarded_rooms.clear()
	_rewarded_boss_dust.clear()
	_pride_ledger_rooms.clear()
	_counted_encounter_floors.clear()
	_settled = false
	_departure_prepared = false
	MetaProgression.begin_run(run_id)
	run_keepsake_id = MetaProgression.equipped_keepsake
	used_keepsake_guarantees.clear()
	pride_emblem_first_door_used = false
	flawless_pebble_stacks = 0
	boss_keepsake_swapped_floors.clear()
	run_count += 1
	run_seed = randi() if value_seed < 0 else value_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	order.assign(PLAYTEST_ORDER)
	if randomize_realm_order:
		order.assign([0,1,2,3])
		for index in range(3,0,-1):
			var other := rng.randi_range(0,index)
			var saved := order[index]
			order[index] = order[other]
			order[other] = saved
	floor_index = 0
	room_index = 0
	current_room_type = ROOM_TYPE_COMBAT
	current_room_reward = current_realm()
	_reward_bound_floor = 0
	_reward_bound_room = 0
	current_is_miniboss = false
	bonus_max_health = 0.0
	floor_shop_visited = false
	shop_purchased_slots.clear()
	floor_pride_offered = false
	floors_since_pride_offer = 0
	active_hammers.clear()
	floor_hammer_offered = false
	hammers_offered_floor_band = {"band_1_2": false, "band_3_4": false}
	floor_rift_spawned = false
	rift_advance_on_exit = true
	rift_reward_claimed = false
	rift_reroll_count = 0
	rift_state.clear()
	pending_doors.clear()
	_doors_bound_floor = -1
	_doors_bound_room = -1
	_doors_bound_has_rest = true
	_doors_bound_room_type = ""
	boss_entry_side = 0
	boss_direct_upgrade_pending = false
	defeated.clear()
	deprivations.clear()
	run_weapon_id = MetaProgression.equipped_weapon
	var edict_snap := MetaProgression.active_edict_snapshot()
	run_edict_ranks = (edict_snap.get("ranks", EdictCatalog.default_ranks()) as Dictionary).duplicate()
	run_total_heat = int(edict_snap.get("total_heat", 0))
	run_extreme_measures_rank = int(edict_snap.get("extreme_measures_rank", 0))
	var start_deps: Array = edict_snap.get("starting_deprivations", [])
	for dep_realm in start_deps:
		var dep_int := int(dep_realm)
		if not deprivations.has(dep_int):
			deprivations.append(dep_int)
	var limit_sec := float(edict_snap.get("floor_time_limit_sec", 0.0))
	run_floor_timer_remaining = limit_sec if limit_sec > 0.0 else -1.0
	run_bounties_claimed_this_run.clear()
	pending_bounty_claims.clear()
	run_bounty_tier = 0
	if MetaProgression.is_edicts_unlocked():
		var next_tier := MetaProgression.active_bounty_tier(run_weapon_id)
		if next_tier > 0 and run_total_heat >= next_tier:
			run_bounty_tier = next_tier
	shards.clear()
	boons.clear()
	boon_levels.clear()
	boon_rarities.clear()
	fragment_state.clear()
	selections.clear()
	hp = MetaProgression.maximum_health()
	rerolls = MetaProgression.starting_rerolls()
	door_rerolls = MetaProgression.starting_door_rerolls()
	room_door_reroll_count = 0
	shop_reroll_count = 0
	var start_dust := MetaProgression.starting_mind_dust()
	if start_dust > 0:
		mind_dust = start_dust
		mind_dust_changed.emit(mind_dust, start_dust)
	crown_strength = 0.5
	_transitioning = false
	_dead = false
	_starter_given = false
	entry_reward_claimed = false
	suppress_entry_history_voice = false
	_epoch += 1
	room_door_reroll_count = 0
	shop_reroll_count = 0
	_refresh_pending_doors()
	if persist_history:
		MetaProgression.record_history(run_count,last_death_depth,str(last_death_cause))
	changed.emit()
	return true

func start_opening_run(audio: AudioStreamPlayer) -> bool:
	if _transitioning or not begin_run(-1, false):
		return false
	prepare_departure(true)
	_transitioning = true
	_load_current(_epoch, true, true, audio)
	return true

func prepare_departure(completes_opening := false) -> void:
	if _departure_prepared or floor_index != 0 or room_index != 0:
		return
	_departure_prepared = true
	hp = MetaProgression.maximum_health()
	rerolls = MetaProgression.starting_rerolls()
	door_rerolls = MetaProgression.starting_door_rerolls()
	if mind_dust == 0:
		var start_dust := MetaProgression.starting_mind_dust()
		if start_dust > 0:
			mind_dust = start_dust
			mind_dust_changed.emit(mind_dust, start_dust)
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 152013
	var starting := MetaProgression.starting_boon(rng)
	if starting != null:
		boons.append(starting)
		boon_levels[starting.id] = 1
	entry_reward_claimed = false
	_checkpoint_active_run(completes_opening)

func _checkpoint_active_run(completes_opening := false) -> bool:
	if not active or completed or _dead or run_id.is_empty():
		return false
	flush_pending_bounties()
	var snapshot := _active_run_snapshot()
	var ok := MetaProgression.mark_opening_completed(snapshot, _history()) if completes_opening else MetaProgression.save_active_run(snapshot)
	if ok:
		_pending_checkpoint.clear()
		if is_instance_valid(_save_notice):
			_save_notice.queue_free()
			_save_notice = null
			_save_retry = null
	elif not completes_opening:
		_pending_checkpoint = snapshot.duplicate(true)
	return ok

func _active_rift_manager() -> RiftManager:
	if is_instance_valid(current_stage) and "player" in current_stage:
		var p := current_stage.get("player") as Player
		if p != null and p.boons != null:
			return p.boons.rift
	return null


func _rift_suppresses_mind_dust() -> bool:
	var rm := _active_rift_manager()
	if rm != null:
		return rm.suppresses_mind_dust()
	var curses: Variant = rift_state.get("active_curses", [])
	if curses is Array:
		for entry in curses:
			if entry is Dictionary and String(entry.get("curse_id", "")) == "dust_dissipation":
				return true
	return false


func _rift_economy_multiplier() -> float:
	var rm := _active_rift_manager()
	if rm != null:
		return rm.mind_dust_multiplier()
	var bonus := 0.0
	var blessings: Variant = rift_state.get("completed_blessings", [])
	if blessings is Array:
		for entry in blessings:
			if entry is Dictionary and String(entry.get("blessing_id", "")) == "abundant_fissure":
				bonus += RiftManager.blessing_value("abundant_fissure", int(entry.get("tier", RiftManager.TIER_COMMON)))
	return 1.0 + bonus


func add_mind_dust(amount: int) -> void:
	if amount <= 0:
		return
	if _rift_suppresses_mind_dust():
		return
	var scaled := maxi(1, int(round(float(amount) * _rift_economy_multiplier())))
	mind_dust += scaled
	mind_dust_changed.emit(mind_dust, scaled)
	changed.emit()


func add_earned_will(amount: int) -> int:
	if amount <= 0:
		return 0
	var scaled := maxi(1, int(round(float(amount) * _rift_economy_multiplier())))
	earned_will += scaled
	return scaled

func spend_mind_dust(amount: int) -> bool:
	if amount <= 0 or mind_dust < amount:
		return false
	mind_dust -= amount
	mind_dust_changed.emit(mind_dust, -amount)
	changed.emit()
	return true

func _clear_mind_dust() -> void:
	if mind_dust == 0:
		return
	mind_dust = 0
	mind_dust_changed.emit(0, 0)

func _grant_boss_kill_dust(key: String) -> void:
	if _rewarded_boss_dust.has(key):
		return
	_rewarded_boss_dust[key] = true
	add_mind_dust(DUST_BOSS_KILL)

func snapshot() -> Dictionary:
	return _active_run_snapshot()

func _active_run_snapshot() -> Dictionary:
	var boon_ids: Array[String] = []
	for card in boons:
		if card is BoonData:
			boon_ids.append(card.id)
	var serialized_levels: Dictionary = {}
	var serialized_rarities: Dictionary = {}
	for card in boons:
		if card is BoonData:
			var bid := (card as BoonData).id
			serialized_levels[bid] = clampi(int(boon_levels.get(bid, 1)), 1, BoonManager.POM_MAX_LEVEL)
			var r_val := int(boon_rarities.get(bid, int((card as BoonData).rarity)))
			if (card as BoonData).sin == BoonData.Sin.PRIDE or r_val != int(BoonData.Rarity.COMMON):
				serialized_rarities[bid] = r_val
	return {
		"room_schema":MetaProgressionStore.ACTIVE_RUN_ROOM_SCHEMA,
		"run_id":run_id,
		"run_seed":run_seed,
		"order":order.duplicate(),
		"floor_index":floor_index,
		"room_index":room_index,
		"room_type":current_room_type,
		"room_reward":current_room_reward,
		"is_miniboss":current_is_miniboss,
		"bonus_max_health":bonus_max_health,
		"floor_shop_visited":floor_shop_visited,
		"shop_purchased_slots":shop_purchased_slots.duplicate(),
		"floor_pride_offered":floor_pride_offered,
		"floors_since_pride_offer":floors_since_pride_offer,
		"active_hammers":active_hammers.duplicate(),
		"floor_hammer_offered":floor_hammer_offered,
		"hammers_offered_floor_band":hammers_offered_floor_band.duplicate(true),
		"floor_rift_spawned":floor_rift_spawned,
		"rift_advance_on_exit":rift_advance_on_exit,
		"rift_reward_claimed":rift_reward_claimed,
		"rift_reroll_count":rift_reroll_count,
		"rift_state":rift_state.duplicate(true),
		"pending_doors":_copy_doors(pending_doors),
		"boss_entry_side":boss_entry_side,
		"boss_direct_upgrade_pending":boss_direct_upgrade_pending,
		"defeated":defeated.duplicate(),
		"deprivations":deprivations.duplicate(),
		"shards":shards.duplicate(),
		"hp":float(hp if hp > 0.0 else MetaProgression.maximum_health()),
		"boon_ids":boon_ids,
		"boon_levels":serialized_levels,
		"boon_rarities":serialized_rarities,
		"fragment_state":fragment_state.duplicate(true),
		"rerolls":rerolls,
		"door_rerolls":door_rerolls,
		"room_door_reroll_count":room_door_reroll_count,
		"shop_reroll_count":shop_reroll_count,
		"selections":selections.duplicate(true),
		"entry_reward_claimed":entry_reward_claimed,
		"earned_will":earned_will,
		"earned_anchors":earned_anchors,
		"mind_dust":mind_dust,
		"defiance_consumed":MetaProgression.defiance_consumed,
		"defiance_used_count":MetaProgression.defiance_used_count,
		"run_keepsake_id":active_keepsake_id(),
		"used_keepsake_guarantees":used_keepsake_guarantees.duplicate(),
		"pride_emblem_first_door_used":pride_emblem_first_door_used,
		"flawless_pebble_stacks":flawless_pebble_stacks,
		"boss_keepsake_swapped_floors":boss_keepsake_swapped_floors.duplicate(),
		"anchor_watch_used":MetaProgression.anchor_watch_used,
		"run_edict_ranks":EdictCatalog.sanitize_ranks(run_edict_ranks),
		"run_total_heat":run_total_heat,
		"run_extreme_measures_rank":run_extreme_measures_rank,
		"run_weapon_id":run_weapon_id,
		"run_bounty_tier":run_bounty_tier,
		"run_floor_timer_remaining":run_floor_timer_remaining,
		"pending_bounty_claims":pending_bounty_claims.duplicate(true),
	}

func _revived_for_checkpoint(player: Player) -> void:
	var base: Dictionary = _pending_checkpoint if not _pending_checkpoint.is_empty() else MetaProgression.active_run
	if run_id.is_empty() or base.is_empty():
		return
	if str(base.get("run_id","")) != run_id:
		return
	if is_instance_valid(player) and player.boons != null:
		rift_state = player.boons.export_rift_state()
	var updated: Dictionary = base.duplicate(true)
	updated["defiance_consumed"] = MetaProgression.defiance_consumed
	updated["defiance_used_count"] = MetaProgression.defiance_used_count
	updated["anchor_watch_used"] = MetaProgression.anchor_watch_used
	updated["rift_state"] = rift_state.duplicate(true)
	if MetaProgression.save_active_run(updated):
		_pending_checkpoint.clear()
	else:
		_pending_checkpoint = updated

func _flush_pending_checkpoint() -> bool:
	if _pending_checkpoint.is_empty():
		if not is_instance_valid(_save_notice):
			return true
		if not _checkpoint_active_run():
			settlement_error = MetaProgression.last_error if not MetaProgression.last_error.is_empty() else "无法保存当前进度"
			_show_checkpoint_save_failure()
			return false
	elif not MetaProgression.save_active_run(_pending_checkpoint):
		settlement_error = MetaProgression.last_error if not MetaProgression.last_error.is_empty() else "无法保存当前进度"
		_show_checkpoint_save_failure()
		return false
	_pending_checkpoint.clear()
	settlement_error = ""
	if is_instance_valid(_save_notice):
		_save_notice.queue_free()
		_save_notice = null
		_save_retry = null
	if is_instance_valid(current_stage) and current_stage is RealmStage \
			and not bool(current_stage.get("fallen")) and not is_instance_valid(current_stage.get("selection")):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	return true

func _show_checkpoint_save_failure() -> void:
	if is_instance_valid(_save_notice):
		return
	_save_notice = CanvasLayer.new()
	_save_notice.layer = 90
	_save_notice.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_save_notice)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -360
	panel.offset_right = 360
	panel.offset_top = -100
	panel.offset_bottom = 100
	_save_notice.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",18)
	panel.add_child(column)
	var label := Label.new()
	label.text = "当前房间进度尚未保存\n%s\n请重试保存后再切换场景。" % settlement_error
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",24)
	column.add_child(label)
	_save_retry = Button.new()
	_save_retry.text = "重试保存"
	_save_retry.pressed.connect(_flush_pending_checkpoint)
	column.add_child(_save_retry)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## Restores campaign run fields (including mind_dust) from a room-start snapshot.
func restore_snapshot(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	var raw_dust: Variant = data.get("mind_dust", 0)
	if not (raw_dust is int or (raw_dust is float and is_equal_approx(raw_dust, floorf(raw_dust)))) or int(raw_dust) < 0:
		return false
	var restored_boons: Array = []
	var restored_boon_ids: Dictionary = {}
	for boon_id in data.get("boon_ids",[]):
		var bid := str(boon_id)
		var card := _boon_by_id(bid)
		if card == null:
			return false
		restored_boons.append(card)
		restored_boon_ids[bid] = true
	var restored_levels: Dictionary = {}
	for bid in restored_boon_ids:
		restored_levels[bid] = 1
	if data.has("boon_levels"):
		var raw_levels: Variant = data.get("boon_levels")
		if not raw_levels is Dictionary:
			return false
		for raw_key in raw_levels:
			if not raw_key is String or not restored_boon_ids.has(raw_key):
				return false
			var raw_lv: Variant = raw_levels[raw_key]
			if not (raw_lv is int or (raw_lv is float and is_equal_approx(raw_lv, floorf(raw_lv)))):
				return false
			var lv := int(raw_lv)
			if lv < 1 or lv > BoonManager.POM_MAX_LEVEL:
				return false
			restored_levels[raw_key] = lv
	var restored_rarities: Dictionary = {}
	if data.has("boon_rarities"):
		var raw_rarities: Variant = data.get("boon_rarities")
		if not raw_rarities is Dictionary:
			return false
		for raw_key in raw_rarities:
			if not raw_key is String or not restored_boon_ids.has(raw_key):
				return false
			var raw_r: Variant = raw_rarities[raw_key]
			if not (raw_r is int or (raw_r is float and is_equal_approx(raw_r, floorf(raw_r)))):
				return false
			var r_val := int(raw_r)
			if r_val < 0 or r_val > 4:
				return false
			restored_rarities[raw_key] = r_val
	for i in restored_boons.size():
		var card := restored_boons[i] as BoonData
		if card != null and restored_rarities.has(card.id):
			var target_r := int(restored_rarities[card.id])
			if card.sin == BoonData.Sin.PRIDE:
				restored_boons[i] = PrideEffect.with_rarity(card, target_r)
			else:
				restored_boons[i] = BoonOffers.with_rarity(card, target_r)
	if data.has("active_hammers") and not WeaponHammerCatalog.is_valid_active_hammers(data.get("active_hammers")):
		return false
	if data.has("hammers_offered_floor_band") and not data.get("hammers_offered_floor_band") is Dictionary:
		return false
	active = true
	completed = false
	_dead = false
	_settled = false
	_transitioning = false
	run_id = str(data.get("run_id",""))
	run_seed = int(data.get("run_seed",0))
	order.assign(data.get("order",[]))
	floor_index = int(data.get("floor_index",0))
	room_index = int(data.get("room_index",0))
	defeated.assign(data.get("defeated",[]))
	deprivations.assign(data.get("deprivations",[]))
	shards.assign(data.get("shards",[]))
	current_room_type = str(data.get("room_type", _default_room_type_for(room_index)))
	if data.has("room_reward"):
		current_room_reward = int(data.get("room_reward",-1))
		_reward_bound_floor = floor_index
		_reward_bound_room = room_index
	else:
		current_room_reward = -1
		_reward_bound_floor = -1
		_reward_bound_room = -1
	current_is_miniboss = bool(data.get("is_miniboss", current_room_type == ROOM_TYPE_MINIBOSS))
	boss_entry_side = clampi(int(data.get("boss_entry_side", 0)), 0, 1)
	boss_direct_upgrade_pending = bool(data.get("boss_direct_upgrade_pending", false))
	bonus_max_health = maxf(0.0, float(data.get("bonus_max_health", 0.0)))
	floor_shop_visited = bool(data.get("floor_shop_visited", current_room_type == ROOM_TYPE_SHOP))
	shop_purchased_slots.clear()
	if data.has("shop_purchased_slots") and data.get("shop_purchased_slots") is Array:
		for raw_slot in data.get("shop_purchased_slots"):
			var slot_i := int(raw_slot)
			if slot_i >= 0 and slot_i <= 2 and not shop_purchased_slots.has(slot_i):
				shop_purchased_slots.append(slot_i)
	floor_pride_offered = bool(data.get("floor_pride_offered", false))
	floors_since_pride_offer = maxi(0, int(data.get("floors_since_pride_offer", 0)))
	active_hammers.clear()
	if data.has("active_hammers") and data.get("active_hammers") is Array:
		for raw_hid in data.get("active_hammers"):
			if raw_hid is String and WeaponHammerCatalog.is_valid(str(raw_hid)):
				active_hammers.append(str(raw_hid))
	floor_hammer_offered = bool(data.get("floor_hammer_offered", false))
	hammers_offered_floor_band = {"band_1_2": false, "band_3_4": false}
	if data.has("hammers_offered_floor_band") and data.get("hammers_offered_floor_band") is Dictionary:
		var raw_bands: Dictionary = data.get("hammers_offered_floor_band")
		hammers_offered_floor_band["band_1_2"] = bool(raw_bands.get("band_1_2", false))
		hammers_offered_floor_band["band_3_4"] = bool(raw_bands.get("band_3_4", false))
	floor_rift_spawned = bool(data.get("floor_rift_spawned", false))
	rift_advance_on_exit = bool(data.get("rift_advance_on_exit", true))
	rift_reward_claimed = bool(data.get("rift_reward_claimed", false))
	rift_reroll_count = maxi(0, int(data.get("rift_reroll_count", 0)))
	rift_state = data.get("rift_state", {}).duplicate(true) if data.get("rift_state") is Dictionary else {}
	run_keepsake_id = str(data.get("run_keepsake_id", MetaProgression.equipped_keepsake))
	if not KeepsakeCatalog.is_valid(run_keepsake_id):
		run_keepsake_id = MetaProgression.equipped_keepsake
	used_keepsake_guarantees.clear()
	var raw_ug: Variant = data.get("used_keepsake_guarantees", [])
	if raw_ug is Array:
		for gid in raw_ug:
			var s_gid := str(gid)
			if KeepsakeCatalog.is_valid(s_gid) and not used_keepsake_guarantees.has(s_gid):
				used_keepsake_guarantees.append(s_gid)
	pride_emblem_first_door_used = bool(data.get("pride_emblem_first_door_used", false))
	flawless_pebble_stacks = maxi(0, int(data.get("flawless_pebble_stacks", 0)))
	boss_keepsake_swapped_floors.clear()
	var raw_sf: Variant = data.get("boss_keepsake_swapped_floors", [])
	if raw_sf is Array:
		for fl in raw_sf:
			var fi := int(fl)
			if fi >= 0 and fi <= 3 and not boss_keepsake_swapped_floors.has(fi):
				boss_keepsake_swapped_floors.append(fi)
	_counted_encounter_floors.clear()
	pending_doors.clear()
	if data.has("pending_doors") and data.get("pending_doors") is Array:
		for raw_door in data.get("pending_doors"):
			if raw_door is Dictionary:
				var restored_door := _door_entry(
					int(raw_door.get("index", pending_doors.size())),
					int(raw_door.get("room_index", 0)),
					str(raw_door.get("room_type", ROOM_TYPE_COMBAT)),
					int(raw_door.get("reward_type", -1)),
					bool(raw_door.get("is_miniboss", false)),
					str(raw_door.get("label", ""))
				)
				if raw_door.has("keepsake_guaranteed") and not str(raw_door.get("keepsake_guaranteed", "")).is_empty():
					restored_door["keepsake_guaranteed"] = str(raw_door.get("keepsake_guaranteed", ""))
				if raw_door.has("entry_side"):
					restored_door["entry_side"] = clampi(int(raw_door.get("entry_side", 0)), 0, 1)
				if bool(raw_door.get("boss_direct_bonus", false)):
					restored_door["boss_direct_bonus"] = true
				pending_doors.append(restored_door)
		if current_room_type == ROOM_TYPE_SHOP and pending_doors.size() != 2:
			_refresh_pending_doors()
		else:
			_doors_bound_floor = floor_index
			_doors_bound_room = room_index
			_doors_bound_has_rest = has_rest_room()
			_doors_bound_room_type = current_room_type
	else:
		_doors_bound_floor = -1
		_doors_bound_room = -1
		_doors_bound_room_type = ""
		_refresh_pending_doors()
	hp = float(data.get("hp",MetaProgression.maximum_health()))
	boons = restored_boons
	boon_levels = restored_levels
	boon_rarities = restored_rarities
	fragment_state = data.get("fragment_state",{}).duplicate(true)
	rerolls = int(data.get("rerolls",0))
	door_rerolls = clampi(int(data.get("door_rerolls", 0)), 0, 10)
	room_door_reroll_count = clampi(int(data.get("room_door_reroll_count", 0)), 0, 32)
	shop_reroll_count = clampi(int(data.get("shop_reroll_count", 0)), 0, 32)
	selections.clear()
	for entry in data.get("selections",[]):
		if entry is Dictionary:
			selections.append(entry.duplicate(true))
	entry_reward_claimed = bool(data.get("entry_reward_claimed",false))
	earned_will = int(data.get("earned_will",0))
	earned_anchors = int(data.get("earned_anchors",0))
	var restored_dust := int(raw_dust)
	if mind_dust != restored_dust:
		mind_dust = restored_dust
		mind_dust_changed.emit(mind_dust, 0)
	crown_strength = 0.5 * pow(2.4,defeated.size())
	_rewarded_kills.clear()
	_rewarded_rooms.clear()
	_rewarded_boss_dust.clear()
	_pride_ledger_rooms.clear()
	_starter_given = false
	_departure_prepared = true
	_pending_checkpoint.clear()
	suppress_entry_history_voice = true
	MetaProgression.active_run_id = run_id
	if data.has("defiance_used_count"):
		MetaProgression.defiance_used_count = clampi(int(data.get("defiance_used_count", 0)), 0, 3)
	else:
		MetaProgression.defiance_used_count = 1 if bool(data.get("defiance_consumed", false)) else 0
	var max_def := MetaProgression.defiance_charges_max()
	MetaProgression.defiance_consumed = (MetaProgression.defiance_used_count >= max_def) if max_def > 0 else bool(data.get("defiance_consumed", false))
	MetaProgression.anchor_watch_used = bool(data.get("anchor_watch_used", false))
	run_edict_ranks = EdictCatalog.sanitize_ranks(data.get("run_edict_ranks", {}))
	run_total_heat = clampi(int(data.get("run_total_heat", EdictCatalog.total_heat(run_edict_ranks))), 0, EdictCatalog.max_possible_heat())
	run_extreme_measures_rank = clampi(int(data.get("run_extreme_measures_rank", EdictCatalog.rank_of(run_edict_ranks, "h7"))), 0, EdictCatalog.max_rank("h7"))
	var raw_rwid := str(data.get("run_weapon_id", MetaProgression.equipped_weapon))
	run_weapon_id = raw_rwid if WeaponCatalog.is_valid(raw_rwid) else MetaProgression.equipped_weapon
	run_bounty_tier = clampi(int(data.get("run_bounty_tier", 0)), 0, EdictCatalog.MAX_BOUNTY_TIER)
	run_floor_timer_remaining = float(data.get("run_floor_timer_remaining", -1.0))
	run_bounties_claimed_this_run.clear()
	pending_bounty_claims.clear()
	var raw_pending: Variant = data.get("pending_bounty_claims", [])
	if raw_pending is Array:
		for item in raw_pending:
			if item is Dictionary:
				pending_bounty_claims.append((item as Dictionary).duplicate(true))
	flush_pending_bounties()
	_epoch += 1
	changed.emit()
	return true

## Rebuilds the whole campaign from the stored room-start snapshot and installs
## that room. Callers route here instead of begin_run when a checkpoint exists.
func resume_run(stage_scene: PackedScene = null) -> bool:
	if not restore_snapshot(MetaProgression.active_run):
		return false
	var packed := stage_scene if stage_scene != null else load(scene_path()) as PackedScene
	if packed == null:
		return false
	return install_stage(packed) == OK

## Title-screen "return to the stasis hub": lock in the currency the player had
## already earned up to the last room boundary and drop the checkpoint.
func abandon_active_run() -> bool:
	var snapshot: Dictionary = MetaProgression.active_run.duplicate(true)
	if snapshot.is_empty():
		return false
	var raw_pbc: Variant = snapshot.get("pending_bounty_claims", [])
	if raw_pbc is Array:
		for item in raw_pbc:
			if item is Dictionary:
				var d := item as Dictionary
				MetaProgression.claim_heat_bounty(
					str(d.get("weapon_id", "")),
					int(d.get("run_total_heat", 0)),
					str(d.get("boss_slot", "")),
					int(d.get("tier", 0)),
					true
				)
	flush_pending_bounties()
	var id := str(snapshot.get("run_id",""))
	if not id.is_empty() and not MetaProgression.settled_runs.has(id):
		if not MetaProgression.settle_run(id,int(snapshot.get("earned_will",0)),int(snapshot.get("earned_anchors",0))):
			settlement_error = MetaProgression.last_error if not MetaProgression.last_error.is_empty() else "无法保存本局结果"
			return false
	MetaProgression.clear_active_run()
	_settled = true
	_finish_abandoned_run()
	return true

func reset_run() -> void:
	active = false
	completed = false
	_dead = false
	_transitioning = false
	run_id = ""
	earned_will = 0
	earned_anchors = 0
	_clear_mind_dust()
	boons.clear()
	boon_levels.clear()
	boon_rarities.clear()
	fragment_state.clear()
	defeated.clear()
	deprivations.clear()
	run_weapon_id = MetaProgression.equipped_weapon
	var edict_snap := MetaProgression.active_edict_snapshot()
	run_edict_ranks = (edict_snap.get("ranks", EdictCatalog.default_ranks()) as Dictionary).duplicate()
	run_total_heat = int(edict_snap.get("total_heat", 0))
	run_extreme_measures_rank = int(edict_snap.get("extreme_measures_rank", 0))
	var start_deps: Array = edict_snap.get("starting_deprivations", [])
	for dep_realm in start_deps:
		var dep_int := int(dep_realm)
		if not deprivations.has(dep_int):
			deprivations.append(dep_int)
	var limit_sec := float(edict_snap.get("floor_time_limit_sec", 0.0))
	run_floor_timer_remaining = limit_sec if limit_sec > 0.0 else -1.0
	run_bounties_claimed_this_run.clear()
	pending_bounty_claims.clear()
	run_bounty_tier = 0
	if MetaProgression.is_edicts_unlocked():
		var next_tier := MetaProgression.active_bounty_tier(run_weapon_id)
		if next_tier > 0 and run_total_heat >= next_tier:
			run_bounty_tier = next_tier
	shards.clear()
	selections.clear()
	floor_index = 0
	room_index = 0
	current_room_type = ROOM_TYPE_COMBAT
	current_room_reward = -1
	_reward_bound_floor = -1
	_reward_bound_room = -1
	current_is_miniboss = false
	bonus_max_health = 0.0
	floor_shop_visited = false
	shop_purchased_slots.clear()
	floor_pride_offered = false
	floors_since_pride_offer = 0
	active_hammers.clear()
	floor_hammer_offered = false
	hammers_offered_floor_band = {"band_1_2": false, "band_3_4": false}
	floor_rift_spawned = false
	rift_advance_on_exit = true
	rift_reward_claimed = false
	rift_reroll_count = 0
	rift_state.clear()
	pending_doors.clear()
	_doors_bound_floor = -1
	_doors_bound_room = -1
	_doors_bound_has_rest = true
	_doors_bound_room_type = ""
	boss_entry_side = 0
	boss_direct_upgrade_pending = false
	run_keepsake_id = ""
	used_keepsake_guarantees.clear()
	pride_emblem_first_door_used = false
	flawless_pebble_stacks = 0
	boss_keepsake_swapped_floors.clear()
	_counted_encounter_floors.clear()
	run_edict_ranks = EdictCatalog.default_ranks()
	run_total_heat = 0
	run_extreme_measures_rank = 0
	run_weapon_id = MetaProgression.equipped_weapon
	run_bounty_tier = 0
	run_floor_timer_remaining = -1.0
	run_bounties_claimed_this_run.clear()
	pending_bounty_claims.clear()
	hp = -1.0
	run_seed = 0
	order.clear()
	rerolls = RunState.STARTING_REROLLS
	door_rerolls = 0
	room_door_reroll_count = 0
	shop_reroll_count = 0
	crown_strength = 0.5
	_rewarded_kills.clear()
	_rewarded_rooms.clear()
	_rewarded_boss_dust.clear()
	_pride_ledger_rooms.clear()
	entry_reward_claimed = false
	suppress_entry_history_voice = false
	_departure_prepared = false
	_pending_checkpoint.clear()
	_starter_given = false
	current_stage = null
	_epoch += 1
	changed.emit()

func _finish_abandoned_run() -> void:
	reset_run()

func reset_campaign() -> bool:
	if not MetaProgression.reset_profile():
		return false
	run_count = 0
	last_death_depth = 0
	last_death_cause = &""
	_settled = false
	settlement_error = ""
	if is_instance_valid(_save_notice):
		_save_notice.queue_free()
	_save_notice = null
	_save_retry = null
	_finish_abandoned_run()
	return true

func _boon_by_id(id: String) -> BoonData:
	for card in BoonCatalog.all():
		if card.id == id:
			return card
	return null

func _history() -> Dictionary:
	return {"run_count":run_count,"last_depth":last_death_depth,"death_cause":str(last_death_cause)}

func settle_rewards() -> bool:
	# Standalone cinematic fixtures do not own a campaign economy.
	if run_id.is_empty():
		return true
	flush_pending_bounties()
	if _settled or MetaProgression.settled_runs.has(run_id):
		_settled = true
	else:
		_settled = MetaProgression.settle_run(run_id,earned_will,earned_anchors,_history())
	if _settled:
		settlement_error = ""
		if is_instance_valid(_save_notice):
			_save_notice.queue_free()
		_save_notice = null
		_save_retry = null
	else:
		settlement_error = MetaProgression.last_error if not MetaProgression.last_error.is_empty() else "无法保存本局结果"
		_show_save_failure()
	return _settled

func _show_save_failure() -> void:
	if is_instance_valid(_save_notice):
		return
	_save_notice = CanvasLayer.new()
	_save_notice.layer = 90
	_save_notice.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_save_notice)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -360
	panel.offset_right = 360
	panel.offset_top = -100
	panel.offset_bottom = 100
	_save_notice.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",18)
	panel.add_child(column)
	var label := Label.new()
	label.text = "本局收益尚未保存\n%s\n收益仍保留，请重试保存后再开始新挑战。请勿退出游戏。" % settlement_error
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",24)
	column.add_child(label)
	_save_retry = Button.new()
	_save_retry.text = "重试保存"
	_save_retry.pressed.connect(settle_rewards)
	column.add_child(_save_retry)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func final_duel_defeated(stage: Node, actor: Enemy) -> void:
	if stage != current_stage or floor_index != 4 or not active or _dead or _settled:
		return
	if not is_instance_valid(actor) or not actor.health.is_dead() or stage.encounter.boss != actor:
		return
	var id := actor.get_instance_id()
	if not _rewarded_kills.has(id):
		_rewarded_kills[id] = true
		add_earned_will(KILL_WILL)
	var room_key := "4:0"
	if not _rewarded_rooms.has(room_key):
		_rewarded_rooms[room_key] = true
		add_earned_will(ROOM_WILL)
	_grant_boss_kill_dust(room_key)
	_try_claim_heat_bounty("pride")
	changed.emit()

func _enemy_defeated(stage: Node, actor: Enemy) -> void:
	if stage != current_stage or not active or _dead or _settled or not is_instance_valid(actor) or not actor.health.is_dead() or not stage.enemies.has(actor):
		return
	var id := actor.get_instance_id()
	if _rewarded_kills.has(id):
		return
	_rewarded_kills[id] = true
	add_earned_will(KILL_WILL)
	if bool(stage.get("boss_room")) and actor == stage.get("boss"):
		_grant_boss_kill_dust("%d:%d" % [floor_index, room_index])
	elif actor.is_elite:
		add_mind_dust(DUST_ELITE_KILL)
	changed.emit()

func _stage_cleared(stage: Node) -> void:
	if stage != current_stage or not active or _dead or _settled or not bool(stage.get("cleared")):
		return
	# Rest sanctuaries, shop rooms, and rift transition rooms are non-combat stops,
	# never paid clear rooms and never consume rift curse timers.
	if bool(stage.get("rest_room")) or bool(stage.get("shop_room")) or bool(stage.get("rift_room")):
		return
	var key := "%d:%d" % [floor_index,room_index]
	if _rewarded_rooms.has(key):
		return
	_rewarded_rooms[key] = true
	add_earned_will(ROOM_WILL)
	if not bool(stage.get("boss_room")):
		add_mind_dust(DUST_ROOM_CLEAR)
	if "player" in stage and stage.get("player") is Player:
		var stage_player := stage.get("player") as Player
		stage_player.boons.notify_room_cleared(key)
		var combat_kind := ROOM_TYPE_BOSS if bool(stage.get("boss_room")) else (ROOM_TYPE_MINIBOSS if bool(stage.get("is_miniboss")) else ROOM_TYPE_COMBAT)
		stage_player.boons.notify_combat_room_cleared(key, combat_kind)
		rift_state = stage_player.boons.export_rift_state()
		hp = stage_player.health.health
		var active_ks := active_keepsake_id()
		var was_damaged := bool(stage.call("was_player_damaged_in_room")) if stage.has_method("was_player_damaged_in_room") else false
		if not active_ks.is_empty():
			MetaProgression.record_keepsake_room_clear_once(run_id, key, active_ks, not was_damaged)
		elif not was_damaged:
			MetaProgression.record_keepsake_room_clear_once(run_id, key, "", true)
		if not was_damaged and active_ks == "flawless_pebble":
			flawless_pebble_stacks += 1
			stage_player.boons.set_keepsake_bonuses(keepsake_flawless_bonuses())
	changed.emit()


func active_keepsake_id() -> String:
	if not run_keepsake_id.is_empty() and KeepsakeCatalog.is_valid(run_keepsake_id):
		return run_keepsake_id
	return MetaProgression.equipped_keepsake


func active_keepsake_rank() -> int:
	return MetaProgression.keepsake_rank(active_keepsake_id())


func has_unused_keepsake_guarantee(id: String = "") -> bool:
	var target := active_keepsake_id() if id.is_empty() else id
	return KeepsakeCatalog.is_sin_guarantee_keepsake(target) and not used_keepsake_guarantees.has(target)


func consume_keepsake_guarantee(id: String = "") -> bool:
	var target := active_keepsake_id() if id.is_empty() else id
	if not KeepsakeCatalog.is_sin_guarantee_keepsake(target):
		return false
	if used_keepsake_guarantees.has(target):
		return false
	used_keepsake_guarantees.append(target)
	return true


func keepsake_rare_epic_bonus_for_sin(sin_index: int) -> float:
	var ks_id := active_keepsake_id()
	if not KeepsakeCatalog.is_sin_guarantee_keepsake(ks_id):
		return 0.0
	if KeepsakeCatalog.guaranteed_sin(ks_id) != sin_index:
		return 0.0
	return KeepsakeCatalog.rare_epic_bonus(ks_id, active_keepsake_rank())


func keepsake_rift_rarity_bonus() -> float:
	var ks_id := active_keepsake_id()
	return KeepsakeCatalog.rift_rarity_bonus(ks_id, active_keepsake_rank())


func keepsake_free_rift_entry() -> bool:
	return KeepsakeCatalog.grants_free_rift_entry(active_keepsake_id())


func keepsake_flawless_bonuses() -> Dictionary:
	if active_keepsake_id() != "flawless_pebble" or flawless_pebble_stacks <= 0:
		return {}
	var rank := active_keepsake_rank()
	return {
		"stacks": flawless_pebble_stacks,
		"flawless_damage_bonus": float(flawless_pebble_stacks) * KeepsakeCatalog.flawless_damage_per_clear("flawless_pebble", rank),
		"flawless_speed_bonus": float(flawless_pebble_stacks) * KeepsakeCatalog.flawless_speed_per_clear("flawless_pebble", rank),
	}


func can_swap_keepsake_on_floor(floor_idx: int = -1) -> bool:
	var target_floor := floor_index if floor_idx < 0 else floor_idx
	if target_floor < 0 or target_floor > 3:
		return false
	return not boss_keepsake_swapped_floors.has(target_floor)


func swap_keepsake_in_run(new_id: String, floor_idx: int = -1) -> bool:
	if not KeepsakeCatalog.is_valid(new_id) or not MetaProgression.is_keepsake_unlocked(new_id):
		return false
	var target_floor := floor_index if floor_idx < 0 else floor_idx
	if floor_idx >= 0 or active:
		if target_floor >= 0 and target_floor <= 3 and boss_keepsake_swapped_floors.has(target_floor):
			return false
	var prev_id := active_keepsake_id()
	if prev_id == new_id:
		return false
	var old_run_ks := run_keepsake_id
	var old_flawless := flawless_pebble_stacks
	var old_swapped := boss_keepsake_swapped_floors.duplicate()
	var old_hp := hp
	var old_shards := shards.duplicate()
	var old_deprivations := deprivations.duplicate()
	var old_boons := boons.duplicate()
	var old_boon_levels := boon_levels.duplicate()
	var old_boon_rarities := boon_rarities.duplicate()
	var old_rift_state := rift_state.duplicate(true)
	var old_active_hammers := active_hammers.duplicate()
	var old_fragment_state := fragment_state.duplicate(true)
	var old_pending := _pending_checkpoint.duplicate(true)

	var stage_player: Player = null
	if is_instance_valid(current_stage) and "player" in current_stage and current_stage.get("player") is Player:
		stage_player = current_stage.get("player") as Player
		# Capture collected boss shard & post-combat player state so the transition checkpoint is coherent.
		capture_player(stage_player)
	if prev_id == "flawless_pebble":
		flawless_pebble_stacks = 0
	run_keepsake_id = new_id
	if target_floor >= 0 and target_floor <= 3 and not boss_keepsake_swapped_floors.has(target_floor):
		boss_keepsake_swapped_floors.append(target_floor)

	var committed := false
	if active and not run_id.is_empty():
		committed = MetaProgression.commit_keepsake_swap(new_id, _active_run_snapshot())
	else:
		committed = MetaProgression.equip_keepsake(new_id, true)
	if not committed:
		run_keepsake_id = old_run_ks
		flawless_pebble_stacks = old_flawless
		boss_keepsake_swapped_floors = old_swapped
		hp = old_hp
		shards = old_shards
		deprivations = old_deprivations
		boons = old_boons
		boon_levels = old_boon_levels
		boon_rarities = old_boon_rarities
		rift_state = old_rift_state
		active_hammers.assign(old_active_hammers)
		fragment_state = old_fragment_state
		_pending_checkpoint = old_pending
		if is_instance_valid(stage_player):
			stage_player.boons.set_keepsake_bonuses(keepsake_flawless_bonuses())
			_sync_stage_keepsake_props(current_stage)
		return false

	_pending_checkpoint.clear()
	if is_instance_valid(stage_player):
		stage_player.boons.set_keepsake_bonuses(keepsake_flawless_bonuses())
		_sync_stage_keepsake_props(current_stage)
	changed.emit()
	return true


func _sync_stage_keepsake_props(stage: Node) -> void:
	if stage == null:
		return
	var ks_id := active_keepsake_id()
	if "active_keepsake_id" in stage:
		stage.set("active_keepsake_id", ks_id)
	if "keepsake_free_rift" in stage:
		stage.set("keepsake_free_rift", keepsake_free_rift_entry())
	if "keepsake_rift_rarity_bonus" in stage:
		stage.set("keepsake_rift_rarity_bonus", keepsake_rift_rarity_bonus())
	if "keepsake_sin_rare_bonus" in stage:
		var sin_map := {}
		for s in 4:
			var b := keepsake_rare_epic_bonus_for_sin(s)
			if b > 0.0:
				sin_map[s] = b
		stage.set("keepsake_sin_rare_bonus", sin_map)
	if "boss_keepsake_swap_available" in stage:
		stage.set("boss_keepsake_swap_available", can_swap_keepsake_on_floor())
	if stage.has_method("refresh_keepsake_runtime"):
		stage.call("refresh_keepsake_runtime")

func _depth_index(depth: int) -> int:
	return clampi(floor_index if depth < 0 else depth,0,3)

func current_edict_snapshot() -> Dictionary:
	var unlocked := run_total_heat > 0 or EdictCatalog.total_heat(run_edict_ranks) > 0 or MetaProgression.is_edicts_unlocked()
	return EdictCatalog.active_snapshot(run_edict_ranks, unlocked)


func edict_damage_multiplier() -> float:
	if run_total_heat <= 0 and EdictCatalog.total_heat(run_edict_ranks) <= 0:
		return 1.0
	return float(current_edict_snapshot().get("enemy_damage_mult", 1.0))


func edict_tempo_multiplier() -> float:
	if run_total_heat <= 0 and EdictCatalog.total_heat(run_edict_ranks) <= 0:
		return 1.0
	return float(current_edict_snapshot().get("enemy_tempo_mult", 1.0))


func extreme_measures_rank() -> int:
	return clampi(run_extreme_measures_rank, 0, EdictCatalog.max_rank("h7"))


func _try_claim_heat_bounty(boss_slot: String) -> Dictionary:
	if not active or run_bounty_tier <= 0 or run_total_heat < run_bounty_tier:
		return {"claimed": false, "reason": "inactive"}
	if not EdictCatalog.is_valid_boss_slot(boss_slot):
		return {"claimed": false, "reason": "invalid_slot"}
	var result := MetaProgression.claim_heat_bounty(run_weapon_id, run_total_heat, boss_slot, run_bounty_tier, true)
	if bool(result.get("claimed", false)):
		run_bounties_claimed_this_run.append(result)
		heat_bounty_claimed.emit(result)
		if is_instance_valid(current_stage) and current_stage.has_method("notify_bounty_claimed"):
			current_stage.call("notify_bounty_claimed", result)
	elif str(result.get("reason", "")) == "save_failed":
		_queue_pending_bounty(run_weapon_id, run_total_heat, boss_slot, run_bounty_tier)
	return result


func _queue_pending_bounty(weapon_id: String, total_heat: int, boss_slot: String, tier: int) -> void:
	for entry in pending_bounty_claims:
		if str(entry.get("weapon_id", "")) == weapon_id \
				and int(entry.get("tier", 0)) == tier \
				and str(entry.get("boss_slot", "")) == boss_slot:
			return
	pending_bounty_claims.append({
		"weapon_id": weapon_id,
		"run_total_heat": total_heat,
		"boss_slot": boss_slot,
		"tier": tier,
	})


## Retries any first-clear bounty claims that previously hit a transient disk write failure.
## Idempotent: once claimed or already present in the ledger, the queued entry is cleared.
func flush_pending_bounties() -> bool:
	if pending_bounty_claims.is_empty():
		return true
	var remaining: Array[Dictionary] = []
	for entry in pending_bounty_claims:
		var wid := str(entry.get("weapon_id", ""))
		var total_h := int(entry.get("run_total_heat", 0))
		var slot := str(entry.get("boss_slot", ""))
		var tier := int(entry.get("tier", 0))
		var res := MetaProgression.claim_heat_bounty(wid, total_h, slot, tier, true)
		if bool(res.get("claimed", false)):
			run_bounties_claimed_this_run.append(res)
			heat_bounty_claimed.emit(res)
			if is_instance_valid(current_stage) and current_stage.has_method("notify_bounty_claimed"):
				current_stage.call("notify_bounty_claimed", res)
		elif str(res.get("reason", "")) == "save_failed":
			remaining.append(entry)
	pending_bounty_claims = remaining
	return pending_bounty_claims.is_empty()


func hp_scale(depth: int = -1) -> float:
	return float(HP_SCALES[_depth_index(depth)])

func damage_scale(depth: int = -1) -> float:
	return float(DAMAGE_SCALES[_depth_index(depth)]) * edict_damage_multiplier()

func tempo_scale(depth: int = -1, active_deprivations = null) -> float:
	var values: Array = deprivations if active_deprivations == null else active_deprivations
	var value := float(TEMPO_SCALES[_depth_index(depth)])
	if values.has(0):
		value += SLOTH_HASTE
	return value


func combined_tempo_scale(depth: int = -1, active_deprivations = null) -> float:
	return tempo_scale(depth, active_deprivations) * edict_tempo_multiplier()

func difficulty_profile(depth: int = -1) -> Dictionary:
	return {
		"hp_scale":hp_scale(depth),
		"damage_scale":damage_scale(depth),
		"tempo_scale":tempo_scale(depth),
	}


func boss_hp_scale(depth: int = -1) -> float:
	return float(BOSS_HP_SCALES[_depth_index(depth)])


func boss_damage_scale(depth: int = -1) -> float:
	return float(BOSS_DAMAGE_SCALES[_depth_index(depth)]) * edict_damage_multiplier()


func boss_tempo_scale(depth: int = -1, active_deprivations = null) -> float:
	var values: Array = deprivations if active_deprivations == null else active_deprivations
	var value := float(BOSS_TEMPO_SCALES[_depth_index(depth)])
	if values.has(0):
		value += SLOTH_HASTE
	return value


func boss_difficulty_profile(depth: int = -1) -> Dictionary:
	return {
		"hp_scale": boss_hp_scale(depth),
		"damage_scale": boss_damage_scale(depth),
		"tempo_scale": boss_tempo_scale(depth),
	}

## Backward-compatible scalar entry: it keeps meaning the damage multiplier.
func difficulty(depth: int = -1) -> float:
	return damage_scale(depth)

func current_realm() -> int:
	return order[floor_index] if floor_index < order.size() else -1

## The pre-boss rest sanctuary exists only until Sloth is deprived; afterwards
## every later floor drops straight from the second combat room into the boss.
func has_rest_room(active_deprivations = null) -> bool:
	var values: Array = deprivations if active_deprivations == null else active_deprivations
	return not values.has(PsycheFragments.SLOTH)

func rooms_in_floor(active_deprivations = null) -> int:
	return 6 if has_rest_room(active_deprivations) else 5

## Human-facing 1-based room number. With the sanctuary slots 0..5 map to 1..6;
## without it room 4 (rest) is skipped and the boss (slot 5) displays as room 5.
func display_room_number(room: int = -1, active_deprivations = null) -> int:
	var index := room_index if room < 0 else room
	if has_rest_room(active_deprivations):
		return clampi(index + 1, 1, 6)
	if index >= ROOM_BOSS:
		return 5
	return clampi(index + 1, 1, 5)

func is_shop_room() -> bool:
	return floor_index < 4 and current_room_type == ROOM_TYPE_SHOP

func is_miniboss_room() -> bool:
	return floor_index < 4 and (current_is_miniboss or current_room_type == ROOM_TYPE_MINIBOSS)

func is_rest_room() -> bool:
	return floor_index < 4 and room_index == ROOM_REST

func is_boss_room() -> bool:
	return floor_index < 4 and room_index == ROOM_BOSS

func is_rift_room() -> bool:
	return floor_index < 4 and current_room_type == ROOM_TYPE_RIFT

## Deterministic per-floor Rift portal slot: at most 1 per floor, strictly in Room 1, 2, or 4.
func rift_spawn_slot_for_floor(floor_idx: int = -1) -> int:
	var f := floor_index if floor_idx < 0 else floor_idx
	if f < 0 or f >= 4:
		return -1
	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(run_seed * 131 + (f + 1) * 7919 + 0x51F7))
	var slots: Array[int] = [ROOM_COMBAT_1, ROOM_COMBAT_2, ROOM_COMBAT_4]
	return slots[rng.randi_range(0, slots.size() - 1)]

func should_spawn_floor_rift() -> bool:
	if not active or floor_index >= 4 or floor_rift_spawned:
		return false
	if current_room_type != ROOM_TYPE_COMBAT or current_is_miniboss:
		return false
	return room_index == rift_spawn_slot_for_floor(floor_index)

func _default_room_type_for(slot: int) -> String:
	match slot:
		ROOM_REST:
			return ROOM_TYPE_REST
		ROOM_BOSS:
			return ROOM_TYPE_BOSS
	return ROOM_TYPE_COMBAT

func room_reward_for(floor_idx: int = -1, room_idx: int = -1) -> int:
	var target_floor := floor_index if floor_idx < 0 else floor_idx
	var target_room := room_index if room_idx < 0 else room_idx
	if room_idx < 0 and floor_idx < 0 and current_room_reward >= 0 \
			and _reward_bound_floor == floor_index and _reward_bound_room == room_index:
		return current_room_reward
	if target_floor < 4 and target_room == ROOM_COMBAT_2:
		return int(DoorRewardMarker.Reward.RESONANCE)
	return -1

func _copy_doors(doors: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for door in doors:
		result.append(door.duplicate(true))
	return result

func _door_entry(index: int, target_room: int, room_type: String, reward_type: int,
		is_miniboss := false, label := "") -> Dictionary:
	return {
		"index": index,
		"room_index": target_room,
		"room_type": room_type,
		"reward_type": reward_type,
		"is_miniboss": is_miniboss,
		"label": label,
	}

func _pick_unique_reward(rng: RandomNumberGenerator, pool: Array[int], used: Dictionary) -> int:
	var available: Array[int] = []
	for reward in pool:
		if not used.has(reward):
			available.append(reward)
	if available.is_empty():
		for reward in CORE_GROWTH_REWARDS:
			if not used.has(reward):
				available.append(reward)
	if available.is_empty():
		return int(DoorRewardMarker.Reward.MIND_DUST)
	var chosen := available[rng.randi_range(0, available.size() - 1)]
	used[chosen] = true
	return chosen

func _shuffle_doors(rng: RandomNumberGenerator, doors: Array[Dictionary]) -> void:
	for i in range(doors.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := doors[i]
		doors[i] = doors[j]
		doors[j] = tmp
	for i in doors.size():
		doors[i]["index"] = i

## Deterministic exit-door generator for a given (floor, room) node on the 5-6
## room progression graph. Guarantees strict reward deduplication per exit,
## Room-4 shop guarantee when Room 3 was not a shop, and Pride anti-drought
## (at least once every 2 floors).
func hammer_band_key(target_floor: int = -1) -> String:
	var f := floor_index if target_floor < 0 else target_floor
	return "band_1_2" if f <= 1 else "band_3_4"


func hammer_band_target(target_floor: int = -1) -> int:
	var f := floor_index if target_floor < 0 else target_floor
	return 1 if f <= 1 else MAX_HAMMERS_PER_RUN


func can_offer_hammer_in_shop() -> bool:
	return active_hammers.size() < MAX_HAMMERS_PER_RUN


func has_hammer(hammer_id: String) -> bool:
	return active_hammers.has(hammer_id)


func add_active_hammer(hammer_id: String, weapon_id: String = "") -> bool:
	if active_hammers.size() >= MAX_HAMMERS_PER_RUN:
		return false
	var target_weapon := weapon_id
	if target_weapon.is_empty():
		target_weapon = WeaponHammerCatalog.weapon_of(hammer_id)
	if not WeaponHammerCatalog.can_equip(target_weapon, active_hammers, hammer_id):
		return false
	active_hammers.append(hammer_id)
	return true


func generate_exit_doors(target_floor: int = -1, target_room: int = -1,
		shop_visited_override = null, pride_offered_override = null,
		since_pride_override = null, active_deprivations = null,
		room_type_override = null, hammer_count_override = null,
		hammer_offered_override = null) -> Array[Dictionary]:
	var f := floor_index if target_floor < 0 else target_floor
	var r := room_index if target_room < 0 else target_room
	if f >= 4 or order.size() != 4:
		return []
	var has_rest := has_rest_room(active_deprivations)
	var shop_visited := floor_shop_visited if shop_visited_override == null else bool(shop_visited_override)
	var pride_offered := floor_pride_offered if pride_offered_override == null else bool(pride_offered_override)
	var since_pride := floors_since_pride_offer if since_pride_override == null else int(since_pride_override)
	var hammer_count := active_hammers.size() if hammer_count_override == null else maxi(0, int(hammer_count_override))
	var hammer_offered := floor_hammer_offered if hammer_offered_override == null else bool(hammer_offered_override)
	var hammer_needed_in_band := hammer_count < MAX_HAMMERS_PER_RUN and hammer_count < hammer_band_target(f)
	var can_offer_hammer := hammer_needed_in_band and not hammer_offered
	var force_hammer_guarantee := can_offer_hammer and (f == 1 or f == 3)
	var eff_room_type := current_room_type if room_type_override == null else str(room_type_override)
	var in_shop := (target_room < 0 or r == room_index) and eff_room_type == ROOM_TYPE_SHOP
	if eff_room_type == ROOM_TYPE_RIFT:
		var target_slot := r + 1 if rift_advance_on_exit else r
		if rift_advance_on_exit and r == ROOM_COMBAT_4 and not has_rest:
			target_slot = ROOM_BOSS
		var target_type := _default_room_type_for(target_slot)
		var reward_val := order[f] if target_type == ROOM_TYPE_COMBAT else -1
		return [_door_entry(0, target_slot, target_type, reward_val, false, "归返主线")]
	var realm := order[f]
	var rng := RandomNumberGenerator.new()
	var seed_mix: int = run_seed + (f + 1) * 7919 + (r + 1) * 104729 + realm * 131
	if shop_visited:
		seed_mix += 4099
	if pride_offered:
		seed_mix += 8191
	seed_mix += since_pride * 521
	seed_mix += hammer_count * 12289
	if hammer_offered:
		seed_mix += 16381
	rng.seed = seed_mix
	var doors: Array[Dictionary] = []
	var used: Dictionary = {}
	match r:
		ROOM_COMBAT_1:
			# Room 1 clear -> 2 mutually exclusive core growth doors to Room 2.
			var sin_pool: Array[int] = [realm, 0, 1, 2, 3]
			var first_reward := _pick_unique_reward(rng, sin_pool, used)
			var second_reward := _pick_unique_reward(rng, UTILITY_GROWTH_REWARDS, used)
			doors.append(_door_entry(0, ROOM_COMBAT_2, ROOM_TYPE_COMBAT, first_reward, false))
			doors.append(_door_entry(1, ROOM_COMBAT_2, ROOM_TYPE_COMBAT, second_reward, false))
			_shuffle_doors(rng, doors)
			_apply_keepsake_door_guarantee(doors)
		ROOM_COMBAT_2:
			# Room 2 clear -> 2-3 doors leading into Room 3 fork (Shop / Miniboss / Combat).
			var door_count := 3 if rng.randf() < 0.78 else 2
			if rng.randf() < 0.72:
				used[int(DoorRewardMarker.Reward.SHOP)] = true
				doors.append(_door_entry(doors.size(), ROOM_BRANCH, ROOM_TYPE_SHOP, int(DoorRewardMarker.Reward.SHOP), false))
			var miniboss_pool: Array[int] = [realm, int(DoorRewardMarker.Reward.RESONANCE), 0, 1, 2, 3]
			var mb_reward := _pick_unique_reward(rng, miniboss_pool, used)
			doors.append(_door_entry(doors.size(), ROOM_BRANCH, ROOM_TYPE_MINIBOSS, mb_reward, true))
			while doors.size() < door_count:
				var want_hammer := can_offer_hammer and not used.has(int(DoorRewardMarker.Reward.HAMMER)) \
					and rng.randf() < (0.50 if (f == 1 or f == 3) else 0.45)
				var want_pride := not want_hammer and not pride_offered \
					and not used.has(int(DoorRewardMarker.Reward.PRIDE)) and rng.randf() < 0.35
				var reward: int
				if want_hammer:
					reward = int(DoorRewardMarker.Reward.HAMMER)
					used[reward] = true
				elif want_pride:
					reward = int(DoorRewardMarker.Reward.PRIDE)
					used[reward] = true
				else:
					reward = _pick_unique_reward(rng, CORE_GROWTH_REWARDS, used)
				doors.append(_door_entry(doors.size(), ROOM_BRANCH, ROOM_TYPE_COMBAT, reward, false))
			_shuffle_doors(rng, doors)
			_apply_keepsake_door_guarantee(doors)
		ROOM_BRANCH:
			# Room 3 clear -> 2-3 doors into Room 4 with Shop guarantee, Pride anti-drought,
			# and 2-floor band Daedalus Hammer guarantee (Band 1: floors 0-1, Band 2: floors 2-3).
			# A Room 3 Crown Supply Shop always opens exactly 2 exit doors.
			var need_shop := not shop_visited and not in_shop
			var need_pride := since_pride >= 1 and not pride_offered
			if need_shop:
				used[int(DoorRewardMarker.Reward.SHOP)] = true
				doors.append(_door_entry(doors.size(), ROOM_COMBAT_4, ROOM_TYPE_SHOP, int(DoorRewardMarker.Reward.SHOP), false))
			if need_pride or (not pride_offered and rng.randf() < 0.35):
				used[int(DoorRewardMarker.Reward.PRIDE)] = true
				doors.append(_door_entry(doors.size(), ROOM_COMBAT_4, ROOM_TYPE_COMBAT, int(DoorRewardMarker.Reward.PRIDE), false))
			var max_branch_doors := 2 if in_shop else 3
			if doors.size() < max_branch_doors and can_offer_hammer and not used.has(int(DoorRewardMarker.Reward.HAMMER)):
				if force_hammer_guarantee or rng.randf() < 0.50:
					used[int(DoorRewardMarker.Reward.HAMMER)] = true
					doors.append(_door_entry(doors.size(), ROOM_COMBAT_4, ROOM_TYPE_COMBAT, int(DoorRewardMarker.Reward.HAMMER), false))
			var target_count := 2 if in_shop else clampi(maxi(doors.size(), 3 if rng.randf() < 0.65 else 2), 2, 3)
			while doors.size() < target_count:
				var reward := _pick_unique_reward(rng, CORE_GROWTH_REWARDS, used)
				doors.append(_door_entry(doors.size(), ROOM_COMBAT_4, ROOM_TYPE_COMBAT, reward, false))
			_shuffle_doors(rng, doors)
			_apply_keepsake_door_guarantee(doors)
		ROOM_COMBAT_4:
			# Room 4 clear -> Room 5 Rest Sanctuary while Sloth lives, else straight to Boss.
			# A Room 4 Crown Supply Shop opens 2 legal exits while preserving Rest/Boss routing.
			if in_shop:
				if has_rest:
					doors.append(_door_entry(0, ROOM_REST, ROOM_TYPE_REST, -1, false, "静息石室"))
					# 跳过休息房直闯首领：放弃回血，换取击败首领后一次额外心智共振升级。
					var direct := _door_entry(1, ROOM_BOSS, ROOM_TYPE_BOSS, -1, false, "直闯首领 · 共振升级")
					direct["boss_direct_bonus"] = true
					doors.append(direct)
				else:
					doors.append(_door_entry(0, ROOM_BOSS, ROOM_TYPE_BOSS, -1, false, "首领门扉"))
					# 侧门从竞技场侧翼入场，与正门是不同的入场位置。
					var side := _door_entry(1, ROOM_BOSS, ROOM_TYPE_BOSS, -1, false, "首领侧门 · 侧翼入场")
					side["entry_side"] = 1
					doors.append(side)
			elif has_rest:
				doors.append(_door_entry(0, ROOM_REST, ROOM_TYPE_REST, -1, false, "静息石室"))
			else:
				doors.append(_door_entry(0, ROOM_BOSS, ROOM_TYPE_BOSS, -1, false, "首领门扉"))
		ROOM_REST:
			doors.append(_door_entry(0, ROOM_BOSS, ROOM_TYPE_BOSS, -1, false, "首领门扉"))
		ROOM_BOSS:
			if f < 3:
				doors.append(_door_entry(0, ROOM_COMBAT_1, ROOM_TYPE_NEXT_FLOOR, -1, false, "前往下一领域"))
			else:
				doors.append(_door_entry(0, ROOM_COMBAT_1, ROOM_TYPE_THRESHOLD, -1, false, "踏入归返回廊"))
	return doors

func _refresh_pending_doors() -> void:
	if floor_index >= 4 or order.size() != 4:
		pending_doors.clear()
		_doors_bound_floor = floor_index
		_doors_bound_room = room_index
		_doors_bound_has_rest = has_rest_room()
		_doors_bound_room_type = current_room_type
		return
	pending_doors = generate_exit_doors()
	_doors_bound_floor = floor_index
	_doors_bound_room = room_index
	_doors_bound_has_rest = has_rest_room()
	_doors_bound_room_type = current_room_type
	for door in pending_doors:
		var door_reward := int(door.get("reward_type", -1))
		if door_reward == int(DoorRewardMarker.Reward.PRIDE):
			floor_pride_offered = true
			floors_since_pride_offer = 0
		elif door_reward == int(DoorRewardMarker.Reward.HAMMER):
			floor_hammer_offered = true
			hammers_offered_floor_band[hammer_band_key(floor_index)] = true

func exit_doors_for_current_room() -> Array[Dictionary]:
	if floor_index >= 4:
		return []
	if pending_doors.is_empty() or _doors_bound_floor != floor_index \
			or _doors_bound_room != room_index or _doors_bound_has_rest != has_rest_room() \
			or _doors_bound_room_type != current_room_type:
		_refresh_pending_doors()
	return _copy_doors(pending_doors)

func scene_path() -> String:
	if floor_index >= 4:
		return THRESHOLD
	if order.size() != 4:
		return ""
	var suffix := "1"
	if room_index == ROOM_BOSS:
		suffix = "boss"
	elif room_index == ROOM_REST or current_room_type == ROOM_TYPE_SHOP or current_room_type == ROOM_TYPE_RIFT:
		suffix = "rest"
	elif room_index == ROOM_COMBAT_2 or room_index == ROOM_COMBAT_4:
		suffix = "2"
	return "res://maps/realms/%s_%s.tscn" % [REALMS[current_realm()],suffix]

func last_defeated_boss_id() -> String:
	if defeated.is_empty():
		return ""
	var realm_id := int(defeated[defeated.size() - 1])
	if realm_id < 0 or realm_id >= REALMS.size():
		return ""
	return REALMS[realm_id]

func defeat_realm(realm: int) -> bool:
	if not active or _dead or room_index != ROOM_BOSS or realm != current_realm() or defeated.has(realm):
		return false
	defeated.append(realm)
	MetaProgression.record_archive(realm,true)
	if not deprivations.has(realm):
		deprivations.append(realm)
	crown_strength = 0.5 * pow(2.4,defeated.size())
	_try_claim_heat_bounty(EdictCatalog.boss_slot_for_realm(realm))
	Events.sin_defeated.emit(defeated.size())
	realm_completed.emit(realm,defeated.size())
	changed.emit()
	return true

func capture_player(player: Player) -> void:
	hp = player.health.health
	boons = player.boons.all_equipped().duplicate()
	boon_levels = player.boons.export_levels()
	boon_rarities = player.boons.export_rarities()
	rift_state = player.boons.export_rift_state()
	active_hammers.assign(player.get_active_hammers())
	shards.assign(player.fragments.shards)
	fragment_state = {
		"barrier":player.fragments.barrier,"recovery":player.fragments._barrier_recovery,
		"counter":player.fragments._counter_left,"charge":player.fragments.spite_charge,
		"since_combat":player.fragments.since_combat,
		"resonance":player.fragments.resonance_cooldown,
		"room_healed":player.fragments.room_healed,
	}

func _apply_keepsake_door_guarantee(doors: Array[Dictionary]) -> void:
	var ks_id := active_keepsake_id()
	if not has_unused_keepsake_guarantee(ks_id) or doors.is_empty():
		return
	var target_reward := KeepsakeCatalog.guaranteed_door_reward(ks_id)
	if target_reward < 0:
		return
	for d in doors:
		if int(d.get("reward_type", -1)) == target_reward:
			d["keepsake_guaranteed"] = ks_id
			return
	var replace_idx := -1
	for i in doors.size():
		var d := doors[i]
		var rt := str(d.get("room_type", ""))
		var rw := int(d.get("reward_type", -1))
		if rt == ROOM_TYPE_SHOP:
			continue
		if rw >= 0 and rw <= 3:
			replace_idx = i
			break
	if replace_idx < 0:
		for i in doors.size():
			var d := doors[i]
			var rt := str(d.get("room_type", ""))
			var rw := int(d.get("reward_type", -1))
			if rt == ROOM_TYPE_SHOP or rw == int(DoorRewardMarker.Reward.HAMMER) or rw == int(DoorRewardMarker.Reward.PRIDE):
				continue
			replace_idx = i
			break
	if replace_idx < 0:
		for i in doors.size():
			if str(doors[i].get("room_type", "")) != ROOM_TYPE_SHOP:
				replace_idx = i
				break
	if replace_idx >= 0:
		doors[replace_idx]["reward_type"] = target_reward
		doors[replace_idx]["keepsake_guaranteed"] = ks_id


func restore_player(player: Player) -> void:
	MetaProgression.apply_to_player(player)
	player.boons.set_keepsake_bonuses(keepsake_flawless_bonuses())
	player.set_active_hammers(active_hammers)
	active_hammers.assign(player.get_active_hammers())
	if bonus_max_health > 0.0:
		player.stats.set_modifier(&"run_vitality_bonus", {Stats.MAX_HEALTH: {"add": bonus_max_health}})
	else:
		player.stats.remove_modifier(&"run_vitality_bonus")
	if player.boons.all_equipped() != boons or player.boons.export_levels() != boon_levels or player.boons.export_rarities() != boon_rarities:
		player.boons.restore(boons, boon_levels, boon_rarities)
	player.boons.import_rift_state(rift_state, false)
	if not player.boons.pride_reward_granted.is_connected(_on_pride_reward_granted):
		player.boons.pride_reward_granted.connect(_on_pride_reward_granted)
	MetaProgression.record_discoveries(player.boons.all_equipped())
	player.fragments.configure_deprivation(deprivations)
	player.fragments.restore(shards)
	if hp >= 0.0:
		player.health.health = clampf(hp,1.0,player.health.max_health)
	if not fragment_state.is_empty():
		player.fragments.barrier = float(fragment_state.get("barrier",0.0))
		player.fragments._barrier_recovery = float(fragment_state.get("recovery",0.0))
		player.fragments._counter_left = float(fragment_state.get("counter",0.0))
		player.fragments.spite_charge = int(fragment_state.get("charge",0))
		player.fragments.since_combat = float(fragment_state.get("since_combat",0.0))
		player.fragments.resonance_cooldown = float(fragment_state.get("resonance",0.0))
		player.fragments.room_healed = float(fragment_state.get("room_healed",0.0))
	var body := player.get_node_or_null("ShadowBody")
	if body != null and body.has_method("set_fracture_level"):
		body.set_fracture_level(defeated.size())
	var crown := player.get_node_or_null("CrownVoiceSystem")
	if crown != null:
		var allow_entry_voice := room_index == 0 and current_room_type != ROOM_TYPE_RIFT and not suppress_entry_history_voice
		crown.configure_history(run_count,last_death_depth,str(last_death_cause),allow_entry_voice)
		crown.set_fracture_level(defeated.size())
		crown.enter_floor_after_boss(mini(floor_index+1,5),last_defeated_boss_id(),floor_index >= 4 or defeated.size() >= REALMS.size())
	else:
		var radiance := player.get_node_or_null("CrownRadiance") as CrownRadiance
		if radiance == null:
			radiance = CrownRadiance.new()
			radiance.name = "CrownRadiance"
			radiance.position = Vector3(0,1.83,0)
			player.add_child(radiance)
		radiance.set_fracture_level(defeated.size())

func install_stage(packed: PackedScene) -> Error:
	if packed == null or not packed.can_instantiate():
		return ERR_CANT_CREATE
	prepare_departure()
	var next := packed.instantiate()
	if next.has_method("configure_run"):
		next.set("campaign",true)
		next.set("room_index",room_index)
		if "room_type" in next:
			next.set("room_type",current_room_type)
		if "shop_room" in next:
			var is_shop := current_room_type == ROOM_TYPE_SHOP
			next.set("shop_room",is_shop)
			if is_shop:
				next.set("rest_room",false)
				if "shop_purchased_slots" in next:
					next.set("shop_purchased_slots", shop_purchased_slots.duplicate())
				if "shop_offer_options" in next:
					var opts: Dictionary = (next.get("shop_offer_options") as Dictionary).duplicate(true) if next.get("shop_offer_options") is Dictionary else {}
					opts["allow_hammer"] = can_offer_hammer_in_shop()
					next.set("shop_offer_options", opts)
				if "special_reward_handler" in next:
					next.set("special_reward_handler", Callable(self, "_handle_special_reward"))
		if "rift_room" in next:
			var is_rift := current_room_type == ROOM_TYPE_RIFT
			next.set("rift_room", is_rift)
			if is_rift:
				next.set("rest_room", false)
				next.set("shop_room", false)
				if "rift_reward_claimed" in next:
					next.set("rift_reward_claimed", rift_reward_claimed)
				if "rift_reroll_count" in next:
					next.set("rift_reroll_count", rift_reroll_count)
		if "rift_portal_enabled" in next:
			next.set("rift_portal_enabled", should_spawn_floor_rift())
		if "is_miniboss" in next:
			next.set("is_miniboss",current_is_miniboss)
		if "boss_entry_side" in next:
			next.set("boss_entry_side", boss_entry_side if room_index == ROOM_BOSS else 0)
		if "boss_direct_bonus" in next:
			next.set("boss_direct_bonus", boss_direct_upgrade_pending and room_index == ROOM_BOSS)
		next.set("hp_multiplier",hp_scale())
		next.set("difficulty_multiplier",damage_scale())
		next.set("tempo_multiplier",tempo_scale())
		if "edict_snapshot" in next:
			next.set("edict_snapshot", current_edict_snapshot())
		if "extreme_measures_rank" in next:
			next.set("extreme_measures_rank", extreme_measures_rank())
		if "floor_timer_remaining" in next:
			next.set("floor_timer_remaining", run_floor_timer_remaining)
		# The room must not add the Sloth haste a second time when the run
		# director already folded it into tempo_multiplier.
		next.set("tempo_includes_sloth_haste",deprivations.has(0))
		next.set("run_seed",run_seed)
		next.set("rerolls_remaining",rerolls)
		if "door_rerolls_remaining" in next:
			next.set("door_rerolls_remaining", door_rerolls)
		if "room_door_reroll_count" in next:
			next.set("room_door_reroll_count", room_door_reroll_count)
		if "shop_reroll_count" in next:
			next.set("shop_reroll_count", shop_reroll_count)
		if "skip_entry_reward" in next:
			next.set("skip_entry_reward",floor_index == 0 and room_index == 0 and entry_reward_claimed)
		if "room_reward" in next:
			var resolved_reward := room_reward_for()
			next.set("room_reward", resolved_reward)
			if (resolved_reward == int(DoorRewardMarker.Reward.PRIDE) or resolved_reward == int(DoorRewardMarker.Reward.HAMMER)) \
					and current_room_type != ROOM_TYPE_SHOP and room_index != ROOM_REST and room_index != ROOM_BOSS \
					and "special_reward_handler" in next:
				next.set("special_reward_handler", Callable(self, "_handle_special_reward"))
		if next.has_method("configure_exit_doors"):
			next.call("configure_exit_doors",exit_doors_for_current_room())
		_sync_stage_keepsake_props(next)
		next.configure_run(floor_index,deprivations,shards,hp,boons,boon_levels)
		next.realm_defeated.connect(_realm_defeated)
		next.enemy_defeated.connect(_enemy_defeated)
		next.stage_cleared.connect(_stage_cleared)
		next.exit_requested.connect(_stage_exit)
		next.player_fallen.connect(_stage_fallen)
		next.retry_requested.connect(_stage_retry)
		next.hub_requested.connect(_stage_hub, CONNECT_DEFERRED)
		next.title_requested.connect(_stage_title, CONNECT_DEFERRED)
		next.reward_selected.connect(_reward_selected)
		next.reroll_spent.connect(_reroll_spent)
		if next.has_signal("door_rerolled"):
			next.connect("door_rerolled", _door_rerolled)
		if next.has_signal("shop_rerolled"):
			next.connect("shop_rerolled", _shop_rerolled)
		if next.has_signal("resonance_upgraded"):
			next.connect("resonance_upgraded", _resonance_upgraded)
		if next.has_signal("resonance_fallback_granted"):
			next.connect("resonance_fallback_granted", _resonance_fallback_granted)
		if next.has_signal("room_reward_granted"):
			next.connect("room_reward_granted", _room_reward_granted)
		if next.has_signal("shop_item_purchased"):
			next.connect("shop_item_purchased", _shop_item_purchased)
		if next.has_signal("shop_transaction_settled"):
			next.connect("shop_transaction_settled", _shop_transaction_settled)
		if next.has_signal("rift_portal_entered"):
			next.connect("rift_portal_entered", _stage_rift_entered)
		if next.has_signal("rift_offer_accepted"):
			next.connect("rift_offer_accepted", _stage_rift_accepted)
		if next.has_signal("hammer_selected"):
			next.connect("hammer_selected", _hammer_selected)
		if next.has_signal("keepsake_swap_requested"):
			next.connect("keepsake_swap_requested", _on_stage_keepsake_swap)
		if next.has_signal("keepsake_box_open_requested"):
			next.connect("keepsake_box_open_requested", _on_stage_keepsake_box_open)
	elif next.has_signal("title_requested"):
		next.connect("title_requested", _stage_title, CONNECT_DEFERRED)
		if "edict_snapshot" in next:
			next.set("edict_snapshot", current_edict_snapshot())
		if "extreme_measures_rank" in next:
			next.set("extreme_measures_rank", extreme_measures_rank())
		if "floor_timer_remaining" in next:
			next.set("floor_timer_remaining", run_floor_timer_remaining)
	var previous := get_tree().current_scene
	get_tree().paused = false
	get_tree().root.add_child(next)
	get_tree().current_scene = next
	current_stage = next
	if is_instance_valid(previous):
		previous.queue_free()
	if "player" in next and next.get("player") is Player:
		var stage_player := next.get("player") as Player
		if active and next is RealmStage:
			MetaProgression.begin_room("%d:%d:%s" % [floor_index, room_index, current_room_type])
		restore_player(stage_player)
		if active and next is RealmStage and current_room_type != ROOM_TYPE_RIFT:
			var enter_key := "%d:%d" % [floor_index, room_index]
			if not _pride_ledger_rooms.has(enter_key):
				_pride_ledger_rooms[enter_key] = true
				stage_player.boons.notify_room_entered(enter_key)
	suppress_entry_history_voice = false
	if active and next is RealmStage and current_realm() >= 0:
		MetaProgression.record_archive(current_realm())
		if not _counted_encounter_floors.has(floor_index):
			_counted_encounter_floors[floor_index] = true
			MetaProgression.record_realm_encounter_once(run_id, floor_index, current_realm())
	if floor_index >= 4:
		MetaProgression.record_climax_reached()
		threshold_reached.emit()
	# The opening three-card gift is gone: a fresh run starts with the base
	# loadout and meets its first realm card when the first room is cleared,
	# which is also where the realm's mechanic card gets explained.
	_transitioning = false
	changed.emit()
	return OK

func _realm_defeated(stage: Node) -> void:
	if stage != current_stage or not defeat_realm(int(stage.get("realm"))):
		return
	earned_anchors += 1
	_grant_boss_kill_dust("%d:%d" % [floor_index, room_index])
	stage.player.fragments.configure_deprivation(deprivations)
	stage.deprivations.assign(deprivations)
	capture_player(stage.player)

func _reward_selected(stage: Node, card: BoonData) -> void:
	if stage != current_stage or _dead:
		return
	selections.append({"floor":floor_index+1,"room":room_index,"realm":current_realm(),"boon_id":card.id})
	capture_player(stage.player)
	if floor_index == 0 and room_index == 0 and not entry_reward_claimed and stage.get("cleared") != true:
		entry_reward_claimed = true
		_checkpoint_active_run()
	changed.emit()

func _reroll_spent(stage: Node) -> void:
	if stage == current_stage:
		rerolls = maxi(0,int(stage.rerolls_remaining))
		if current_room_type == ROOM_TYPE_RIFT and "rift_reroll_count" in stage:
			rift_reroll_count = clampi(int(stage.get("rift_reroll_count")), 0, 32)
			_checkpoint_active_run()
		changed.emit()


func _door_rerolled(stage: Node, door_index: int, new_door: Dictionary) -> void:
	if stage != current_stage or not active or _dead:
		return
	if "door_rerolls_remaining" in stage:
		door_rerolls = clampi(int(stage.get("door_rerolls_remaining")), 0, 10)
	if "room_door_reroll_count" in stage:
		room_door_reroll_count = clampi(int(stage.get("room_door_reroll_count")), 0, 32)
	if door_index >= 0 and door_index < pending_doors.size():
		pending_doors[door_index] = new_door.duplicate(true)
	elif stage.get("exit_door_options") is Array:
		pending_doors = _copy_doors(stage.get("exit_door_options"))
	# Patch only door-reroll fields onto the existing room-start checkpoint
	# (never snapshot mid-room earned_will/boons/mind_dust from a cleared combat room).
	var base: Dictionary = _pending_checkpoint if not _pending_checkpoint.is_empty() else MetaProgression.active_run
	if not run_id.is_empty() and not base.is_empty() and str(base.get("run_id", "")) == run_id:
		var updated: Dictionary = base.duplicate(true)
		updated["door_rerolls"] = door_rerolls
		updated["room_door_reroll_count"] = room_door_reroll_count
		updated["pending_doors"] = _copy_doors(pending_doors)
		if MetaProgression.save_active_run(updated):
			_pending_checkpoint.clear()
		else:
			_pending_checkpoint = updated
	changed.emit()


func _shop_rerolled(stage: Node, count: int) -> void:
	if stage != current_stage or not active or _dead:
		return
	if "rerolls_remaining" in stage:
		rerolls = clampi(int(stage.get("rerolls_remaining")), 0, 10)
	shop_reroll_count = clampi(count, 0, 32)
	_checkpoint_active_run()
	changed.emit()

func _resonance_upgraded(stage: Node, _card: BoonData, _from_lv: int, _to_lv: int) -> void:
	if stage != current_stage or _dead:
		return
	capture_player(stage.player)
	if _consume_boss_direct_upgrade(stage):
		_checkpoint_active_run()
	changed.emit()


## 「直闯首领」的额外共振升级只发一次：领取后把待发标记清掉并刷新检查点。
func _consume_boss_direct_upgrade(stage: Node) -> bool:
	if not boss_direct_upgrade_pending or room_index != ROOM_BOSS:
		return false
	if not ("_reward_context" in stage) or str(stage.get("_reward_context")) != "boss_direct_bonus":
		return false
	boss_direct_upgrade_pending = false
	return true

func _shop_item_purchased(stage: Node, slot_index: int, _item_kind: int, _price: int, payload: Dictionary) -> void:
	if stage != current_stage or not active or _dead:
		return
	if slot_index >= 0 and slot_index <= 2 and not shop_purchased_slots.has(slot_index):
		shop_purchased_slots.append(slot_index)
	var hp_add := float(payload.get("max_health_add", 0.0))
	if hp_add > 0.0:
		bonus_max_health += hp_add
	if int(payload.get("reroll_add", 0)) > 0 and "rerolls_remaining" in stage:
		rerolls = clampi(int(stage.get("rerolls_remaining")), 0, 10)
	if "player" in stage and stage.get("player") is Player:
		capture_player(stage.get("player"))
	# Defer disk checkpoint for picker-backed shop items (Boon / Pride / Resonance)
	# until the player settles the picker so quitting mid-selection never swallows dust.
	if not bool(payload.get("deferred_picker", false)):
		_checkpoint_active_run()
	changed.emit()

func _shop_transaction_settled(stage: Node) -> void:
	if stage != current_stage or not active or _dead:
		return
	if "player" in stage and stage.get("player") is Player:
		capture_player(stage.get("player"))
	if "rerolls_remaining" in stage:
		rerolls = clampi(int(stage.get("rerolls_remaining")), 0, 10)
	_checkpoint_active_run()
	changed.emit()

func _resonance_fallback_granted(stage: Node, reward_kind: StringName, amount: int, _message: String) -> void:
	if stage != current_stage or not active or _dead:
		return
	if reward_kind == &"mind_dust" and amount > 0:
		add_mind_dust(amount)
	if _consume_boss_direct_upgrade(stage):
		_checkpoint_active_run()

func _room_reward_granted(stage: Node, reward_type: int, payload: Dictionary) -> void:
	if stage != current_stage or not active or _dead:
		return
	var dust_amount := int(payload.get("mind_dust", 0))
	if dust_amount > 0:
		add_mind_dust(dust_amount)
	var hp_add := float(payload.get("max_health_add", 0.0))
	if hp_add > 0.0:
		bonus_max_health += hp_add
		if str(payload.get("source", "")) == "renunciation" and "player" in stage and stage.get("player") is Player:
			var p := stage.get("player") as Player
			p.stats.set_modifier(&"run_vitality_bonus", {Stats.MAX_HEALTH: {"add": bonus_max_health}})
			capture_player(p)
	if reward_type == int(DoorRewardMarker.Reward.VITALITY) and "player" in stage and stage.get("player") is Player:
		capture_player(stage.get("player"))
	changed.emit()


func _handle_special_reward(stage: Node, reward_type: int) -> void:
	if reward_type == int(DoorRewardMarker.Reward.PRIDE):
		_handle_pride_reward(stage, reward_type)
	elif reward_type == int(DoorRewardMarker.Reward.HAMMER):
		_handle_hammer_reward(stage, reward_type)


func _handle_hammer_reward(stage: Node, reward_type: int) -> void:
	if stage != current_stage or reward_type != int(DoorRewardMarker.Reward.HAMMER) or _dead:
		return
	var is_shop_ctx := current_room_type == ROOM_TYPE_SHOP
	var ctx_name := "shop_hammer" if is_shop_ctx else "hammer"
	var realm_idx := clampi(int(stage.get("realm")), 0, RealmStage.TITLES.size() - 1)
	var picker_title := "皇冠补给站 · 认知重铸锤" if is_shop_ctx else ("%s · 认知重铸锤" % RealmStage.TITLES[realm_idx])
	if active_hammers.size() >= MAX_HAMMERS_PER_RUN:
		stage.call("_grant_hammer_fallback", ctx_name, "认知重铸锤已满（2/2） · 保底发放 +%d 思绪尘" % WeaponHammerCatalog.FALLBACK_DUST_AMOUNT)
		return
	stage.call("_offer_hammer_reward", picker_title, ctx_name)


func _hammer_selected(stage: Node, hammer_id: String) -> void:
	if stage != current_stage or _dead:
		return
	var stage_player := stage.get("player") as Player if "player" in stage else null
	if stage_player != null:
		active_hammers.assign(stage_player.get_active_hammers())
	else:
		add_active_hammer(hammer_id)
	if active_hammers.size() >= MAX_HAMMERS_PER_RUN:
		var had_hammer_door := pending_doors.any(func(d: Dictionary) -> bool:
			return int(d.get("reward_type", -1)) == int(DoorRewardMarker.Reward.HAMMER))
		if had_hammer_door:
			_refresh_pending_doors()
			if stage.has_method("configure_exit_doors"):
				stage.call("configure_exit_doors", exit_doors_for_current_room())
	if stage_player != null:
		capture_player(stage_player)
	changed.emit()


func _on_stage_keepsake_box_open(stage: Node) -> void:
	if stage != current_stage or _dead or not is_instance_valid(stage):
		return
	var ui := KEEPSAKE_CABINET_UI.instantiate() as KeepsakeCabinetUI
	ui.name = "BossKeepsakeBoxUI"
	stage.add_child(ui)
	var stage_player := stage.get("player") as Player if "player" in stage else null
	var can_swap := bool(stage.get("boss_keepsake_swap_available")) if "boss_keepsake_swap_available" in stage else can_swap_keepsake_on_floor()
	ui.setup(MetaProgression, stage_player, KeepsakeCabinetUI.Mode.BOSS_BOX, can_swap, Callable(stage, "_commit_boss_keepsake_swap"))
	if stage.has_method("attach_keepsake_picker"):
		stage.call("attach_keepsake_picker", ui)


func _on_stage_keepsake_swap(stage: Node, new_id: String) -> void:
	if stage != current_stage or not active or _dead:
		return
	swap_keepsake_in_run(new_id, floor_index)


func _handle_pride_reward(stage: Node, reward_type: int) -> void:
	if stage != current_stage or reward_type != int(DoorRewardMarker.Reward.PRIDE) or _dead:
		return
	var stage_player := stage.get("player") as Player if "player" in stage else null
	if stage_player != null and BoonOffers.has_unowned_pride(stage_player.boons.all_equipped()):
		var realm_idx := clampi(int(stage.get("realm")), 0, RealmStage.TITLES.size() - 1)
		var min_rarity := BoonData.Rarity.COMMON
		if current_room_type != ROOM_TYPE_SHOP and not pride_emblem_first_door_used \
				and KeepsakeCatalog.grants_first_pride_rare_floor(active_keepsake_id()):
			min_rarity = BoonData.Rarity.RARE
			pride_emblem_first_door_used = true
		stage.call("_offer_reward", false, BoonData.Sin.PRIDE, "%s · 皇冠律令" % RealmStage.TITLES[realm_idx], "", min_rarity)
	else:
		stage.room_reward_granted.emit(stage, int(DoorRewardMarker.Reward.PRIDE), {
			"mind_dust": RealmStage.DUST_DOOR_REWARD,
			"fallback": "all_pride_owned",
		})
		stage.call("_finish_reward")


func _on_pride_reward_granted(_card_id: String, payload: Dictionary) -> void:
	if not active or _dead:
		return
	var dust_amount := int(payload.get("mind_dust", 0))
	if dust_amount > 0:
		add_mind_dust(dust_amount)
	var hp_add := float(payload.get("max_health_add", 0.0))
	if hp_add > 0.0:
		bonus_max_health += hp_add
	changed.emit()

func _stage_rift_entered(stage: Node) -> void:
	if stage != current_stage or _transitioning or _dead or not active:
		return
	var prev_hp := hp
	capture_player(stage.player)
	if stage.has_method("get_floor_timer_remaining"):
		run_floor_timer_remaining = float(stage.call("get_floor_timer_remaining"))
	rerolls = int(stage.rerolls_remaining)
	if not enter_rift_transition(true):
		if stage.has_method("rollback_rift_portal_entry"):
			stage.call("rollback_rift_portal_entry")
			if "player" in stage and stage.get("player") is Player:
				hp = (stage.get("player") as Player).health.health
		else:
			hp = prev_hp
			if stage.has_method("cancel_exit_transition"):
				stage.call("cancel_exit_transition")
		return
	_transitioning = true
	_load_current.call_deferred(_epoch)


func _stage_rift_accepted(stage: Node, _entry: Dictionary) -> void:
	if stage != current_stage or not active or _dead:
		return
	rift_reward_claimed = true
	if "player" in stage and stage.get("player") is Player:
		capture_player(stage.get("player"))
	if "rerolls_remaining" in stage:
		rerolls = clampi(int(stage.get("rerolls_remaining")), 0, 10)
	if "rift_reroll_count" in stage:
		rift_reroll_count = clampi(int(stage.get("rift_reroll_count")), 0, 32)
	_checkpoint_active_run()
	changed.emit()


static func _is_rift_door(door: Dictionary) -> bool:
	return int(door.get("reward_type", -1)) == int(DoorRewardMarker.Reward.RIFT) or str(door.get("room_type", "")) == ROOM_TYPE_RIFT


## Transitions into the quiet shattered-mirror Rift transition room WITHOUT advancing
## `room_index` (never consumes the floor Boss countdown). Builds a single non-RIFT return
## exit door pointing to the originally scheduled next main-line room.
func enter_rift_transition(_entered_after_clear := true, return_door_override: Dictionary = {}) -> bool:
	if not active or _dead or floor_index >= 4 or current_room_type == ROOM_TYPE_RIFT:
		return false
	var old_room_type := current_room_type
	var old_room_reward := current_room_reward
	var old_miniboss := current_is_miniboss
	var old_floor_rift := floor_rift_spawned
	var old_advance := rift_advance_on_exit
	var old_claimed := rift_reward_claimed
	var old_reroll_count := rift_reroll_count
	var old_doors := _copy_doors(pending_doors)
	var old_doors_floor := _doors_bound_floor
	var old_doors_room := _doors_bound_room
	var old_doors_rest := _doors_bound_has_rest
	var old_doors_type := _doors_bound_room_type
	var old_pending := _pending_checkpoint.duplicate(true)

	var return_door: Dictionary = return_door_override.duplicate(true)
	if not return_door.is_empty() and _is_rift_door(return_door):
		return_door.clear()
	if return_door.is_empty():
		var existing := exit_doors_for_current_room()
		for cand in existing:
			if not _is_rift_door(cand):
				return_door = cand.duplicate(true)
				break
	if return_door.is_empty():
		var target_slot := room_index + 1
		if room_index == ROOM_COMBAT_4 and not has_rest_room():
			target_slot = ROOM_BOSS
		target_slot = clampi(target_slot, 0, ROOM_BOSS)
		var target_type := _default_room_type_for(target_slot)
		return_door = _door_entry(0, target_slot, target_type, current_realm() if target_type == ROOM_TYPE_COMBAT else -1, false)
	return_door["index"] = 0
	if str(return_door.get("label", "")).is_empty():
		return_door["label"] = "归返主线"

	floor_rift_spawned = true
	current_room_type = ROOM_TYPE_RIFT
	current_room_reward = int(DoorRewardMarker.Reward.RIFT)
	current_is_miniboss = false
	rift_advance_on_exit = true
	rift_reward_claimed = false
	rift_reroll_count = 0
	pending_doors = [return_door]
	_doors_bound_floor = floor_index
	_doors_bound_room = room_index
	_doors_bound_has_rest = has_rest_room()
	_doors_bound_room_type = ROOM_TYPE_RIFT

	if not _checkpoint_active_run():
		current_room_type = old_room_type
		current_room_reward = old_room_reward
		current_is_miniboss = old_miniboss
		floor_rift_spawned = old_floor_rift
		rift_advance_on_exit = old_advance
		rift_reward_claimed = old_claimed
		rift_reroll_count = old_reroll_count
		pending_doors = old_doors
		_doors_bound_floor = old_doors_floor
		_doors_bound_room = old_doors_room
		_doors_bound_has_rest = old_doors_rest
		_doors_bound_room_type = old_doors_type
		_pending_checkpoint = old_pending
		settlement_error = MetaProgression.last_error if not MetaProgression.last_error.is_empty() else "无法保存当前进度"
		_show_checkpoint_save_failure()
		return false
	MetaProgression.record_rift_entry()
	changed.emit()
	return true


func _stage_exit(stage: Node, chosen_door: Dictionary = {}) -> void:
	if stage != current_stage or _transitioning or _dead or not active:
		return
	if bool(stage.boss_room) and (not defeated.has(current_realm()) or not stage.player.fragments.has_shard(current_realm())):
		if stage.has_method("cancel_exit_transition"):
			stage.call("cancel_exit_transition")
		else:
			stage.transitioning = false
		return
	if current_room_type != ROOM_TYPE_RIFT and _is_rift_door(chosen_door):
		var free_rift := keepsake_free_rift_entry()
		if not RiftPortal.can_player_enter(stage.player, free_rift):
			if stage.has_method("notify_rift_rejected"):
				stage.call("notify_rift_rejected", RiftPortal.REJECT_MESSAGE)
			if stage.has_method("cancel_exit_transition"):
				stage.call("cancel_exit_transition")
			else:
				stage.transitioning = false
			return
		var pre_hp: float = float(stage.player.health.health)
		if not free_rift:
			stage.player.health.apply_rift_cost(RiftPortal.ENTRY_HP_COST, 1.0)
		capture_player(stage.player)
		rerolls = int(stage.rerolls_remaining)
		if not enter_rift_transition(true):
			stage.player.health.health = pre_hp
			hp = pre_hp
			if stage.has_method("cancel_exit_transition"):
				stage.call("cancel_exit_transition")
			else:
				stage.transitioning = false
			return
		_transitioning = true
		_load_current.call_deferred(_epoch)
		return
	capture_player(stage.player)
	if stage.has_method("get_floor_timer_remaining"):
		run_floor_timer_remaining = float(stage.call("get_floor_timer_remaining"))
	rerolls = int(stage.rerolls_remaining)
	if "door_rerolls_remaining" in stage:
		door_rerolls = clampi(int(stage.get("door_rerolls_remaining")), 0, 10)
	if not advance_room(chosen_door):
		if stage.has_method("cancel_exit_transition"):
			stage.call("cancel_exit_transition")
		else:
			stage.transitioning = false
		return
	_transitioning = true
	_load_current.call_deferred(_epoch)

func _default_exit_door() -> Dictionary:
	var doors := exit_doors_for_current_room()
	if doors.is_empty():
		return {}
	return doors[0]

func advance_room(chosen_door: Dictionary = {}) -> bool:
	if not active or _dead or floor_index >= 4:
		return false
	var old_floor := floor_index
	var old_room := room_index
	var old_room_type := current_room_type
	var old_room_reward := current_room_reward
	var old_reward_floor := _reward_bound_floor
	var old_reward_room := _reward_bound_room
	var old_miniboss := current_is_miniboss
	var old_shop_visited := floor_shop_visited
	var old_shop_purchased := shop_purchased_slots.duplicate()
	var old_pride_offered := floor_pride_offered
	var old_since_pride := floors_since_pride_offer
	var old_hammer_offered := floor_hammer_offered
	var old_hammer_bands := hammers_offered_floor_band.duplicate(true)
	var old_floor_rift := floor_rift_spawned
	var old_rift_advance := rift_advance_on_exit
	var old_rift_claimed := rift_reward_claimed
	var old_rift_reroll_count := rift_reroll_count
	var old_door_reroll_count := room_door_reroll_count
	var old_shop_reroll_count := shop_reroll_count
	var old_doors := _copy_doors(pending_doors)
	var old_doors_floor := _doors_bound_floor
	var old_doors_room := _doors_bound_room
	var old_doors_rest := _doors_bound_has_rest
	var old_doors_type := _doors_bound_room_type
	var old_boss_entry_side := boss_entry_side
	var old_boss_direct_pending := boss_direct_upgrade_pending
	var old_fragment_state := fragment_state.duplicate(true)
	var old_pending := _pending_checkpoint.duplicate(true)
	var old_used_guarantees := used_keepsake_guarantees.duplicate()
	var old_floor_timer := run_floor_timer_remaining
	var crossed_floor := false
	if room_index == ROOM_BOSS:
		if not defeated.has(current_realm()) or not shards.has(current_realm()):
			return false
		crossed_floor = true
		var next_limit := float(current_edict_snapshot().get("floor_time_limit_sec", 0.0))
		run_floor_timer_remaining = next_limit if next_limit > 0.0 else -1.0
		floors_since_pride_offer = 0 if floor_pride_offered else (floors_since_pride_offer + 1)
		floor_shop_visited = false
		floor_pride_offered = false
		floor_hammer_offered = false
		floor_rift_spawned = false
		rift_advance_on_exit = true
		rift_reward_claimed = false
		rift_reroll_count = 0
		floor_index += 1
		room_index = ROOM_COMBAT_1
		current_room_type = ROOM_TYPE_COMBAT
		current_room_reward = current_realm() if floor_index < 4 else -1
		_reward_bound_floor = floor_index
		_reward_bound_room = room_index
		current_is_miniboss = false
		boss_entry_side = 0
		boss_direct_upgrade_pending = false
	else:
		var door := chosen_door if not chosen_door.is_empty() else _default_exit_door()
		var next_room := room_index + 1
		if old_room_type == ROOM_TYPE_RIFT:
			if not rift_advance_on_exit:
				next_room = room_index
			elif door.has("room_index"):
				next_room = clampi(int(door.get("room_index", room_index + 1)), 0, ROOM_BOSS)
			elif room_index == ROOM_COMBAT_4 and not has_rest_room():
				next_room = ROOM_BOSS
		elif room_index == ROOM_COMBAT_4 and (not has_rest_room() or int(door.get("room_index", -1)) == ROOM_BOSS or str(door.get("room_type", "")) == ROOM_TYPE_BOSS):
			next_room = ROOM_BOSS
		elif room_index == ROOM_REST:
			next_room = ROOM_BOSS
		room_index = next_room
		rift_advance_on_exit = true
		rift_reward_claimed = false
		rift_reroll_count = 0
		if room_index == ROOM_BOSS:
			var door_targets_boss := door.has("room_index") \
				and int(door.get("room_index", -1)) == ROOM_BOSS or str(door.get("room_type", "")) == ROOM_TYPE_BOSS
			boss_entry_side = clampi(int(door.get("entry_side", 0)), 0, 1) if door_targets_boss else 0
			boss_direct_upgrade_pending = door_targets_boss and bool(door.get("boss_direct_bonus", false))
		else:
			boss_entry_side = 0
			boss_direct_upgrade_pending = false
		if room_index == ROOM_REST:
			current_room_type = ROOM_TYPE_REST
			current_room_reward = -1
			current_is_miniboss = false
		elif room_index == ROOM_BOSS:
			current_room_type = ROOM_TYPE_BOSS
			current_room_reward = -1
			current_is_miniboss = false
		else:
			var raw_type := str(door.get("room_type", ROOM_TYPE_COMBAT))
			if raw_type != ROOM_TYPE_COMBAT and raw_type != ROOM_TYPE_SHOP and raw_type != ROOM_TYPE_MINIBOSS:
				raw_type = ROOM_TYPE_COMBAT
			current_room_type = raw_type
			current_room_reward = int(door.get("reward_type", -1))
			current_is_miniboss = (bool(door.get("is_miniboss", false)) or current_room_type == ROOM_TYPE_MINIBOSS) and current_room_type != ROOM_TYPE_SHOP
			if current_room_type == ROOM_TYPE_SHOP:
				floor_shop_visited = true
		_reward_bound_floor = floor_index
		_reward_bound_room = room_index
	shop_purchased_slots.clear()
	if not fragment_state.is_empty():
		fragment_state["room_healed"] = 0.0
	for old_d in old_doors:
		var kg := str(old_d.get("keepsake_guaranteed", ""))
		if not kg.is_empty() and int(old_d.get("reward_type", -1)) == KeepsakeCatalog.guaranteed_door_reward(kg):
			consume_keepsake_guarantee(kg)
	room_door_reroll_count = 0
	shop_reroll_count = 0
	_refresh_pending_doors()
	if not _checkpoint_active_run():
		floor_index = old_floor
		room_index = old_room
		current_room_type = old_room_type
		current_room_reward = old_room_reward
		_reward_bound_floor = old_reward_floor
		_reward_bound_room = old_reward_room
		current_is_miniboss = old_miniboss
		floor_shop_visited = old_shop_visited
		shop_purchased_slots = old_shop_purchased
		floor_pride_offered = old_pride_offered
		floors_since_pride_offer = old_since_pride
		floor_hammer_offered = old_hammer_offered
		hammers_offered_floor_band = old_hammer_bands
		floor_rift_spawned = old_floor_rift
		rift_advance_on_exit = old_rift_advance
		rift_reward_claimed = old_rift_claimed
		rift_reroll_count = old_rift_reroll_count
		room_door_reroll_count = old_door_reroll_count
		shop_reroll_count = old_shop_reroll_count
		pending_doors = old_doors
		_doors_bound_floor = old_doors_floor
		_doors_bound_room = old_doors_room
		_doors_bound_has_rest = old_doors_rest
		_doors_bound_room_type = old_doors_type
		boss_entry_side = old_boss_entry_side
		boss_direct_upgrade_pending = old_boss_direct_pending
		fragment_state = old_fragment_state
		_pending_checkpoint = old_pending
		used_keepsake_guarantees = old_used_guarantees
		run_floor_timer_remaining = old_floor_timer
		settlement_error = MetaProgression.last_error if not MetaProgression.last_error.is_empty() else "无法保存当前进度"
		_show_checkpoint_save_failure()
		return false
	if crossed_floor:
		inter_floor_transition.emit(old_floor, floor_index)
		if inter_floor_hook.is_valid():
			inter_floor_hook.call(old_floor, floor_index)
	changed.emit()
	return true

func _load_current(epoch: int, require_initial_checkpoint := false, completes_opening := false,
		opening_audio: AudioStreamPlayer = null) -> void:
	if epoch != _epoch or _dead or not active:
		return
	get_tree().paused = true
	var fade := SceneFade.new()
	get_tree().root.add_child(fade)
	if is_instance_valid(opening_audio):
		var start_db := opening_audio.volume_db
		await fade.fade_to_black(0.45, func(progress: float):
			if is_instance_valid(opening_audio):
				opening_audio.volume_db = lerpf(start_db, -60.0, progress))
		if is_instance_valid(opening_audio):
			opening_audio.stop()
	else:
		await fade.fade_to_black(0.22)
	if epoch != _epoch or _dead or not active:
		fade.discard()
		return
	if require_initial_checkpoint and MetaProgression.active_run.get("run_id", "") != run_id:
		if not _checkpoint_active_run(completes_opening):
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			fade.show_error("挑战起点尚未保存，请重试。", func():
				fade.discard()
				_load_current(epoch, true, completes_opening))
			return
	fade.show_loading()
	# Present the overlay before a synchronous load can stall rendering.
	await get_tree().process_frame
	await get_tree().process_frame
	if epoch != _epoch or _dead or not active:
		fade.discard()
		return
	var packed := load(scene_path()) as PackedScene
	if install_stage(packed) != OK:
		_transitioning = false
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		fade.show_error("门扉未能展开，请重试。", func():
			fade.discard()
			_load_current(epoch, require_initial_checkpoint, completes_opening))
		push_error("Cannot load campaign stage: " + scene_path())
		return
	fade.reveal(3,0.35)

func _stage_fallen(stage: Node, cause: StringName) -> void:
	if stage != current_stage:
		return
	record_death(cause)

func _stage_retry(stage: Node) -> void:
	if stage == current_stage:
		restart.call_deferred()

func _stage_hub(stage: Node) -> void:
	if stage == current_stage and _dead:
		var fade: SceneFade = null
		if DisplayServer.get_name() != "headless":
			fade = SceneFade.new()
			fade.set_alpha(1.0)
			get_tree().root.add_child(fade)
		enter_hub("post_death")
		if is_instance_valid(fade):
			fade.reveal(2, 0.34)

func _stage_title(stage: Node) -> void:
	if stage == current_stage:
		return_to_title()

func enter_hub(reason := "") -> void:
	if (_dead or completed) and not settle_rewards():
		return
	if MetaProgression.has_active_run() or get_tree().current_scene is StasisHub:
		return
	var hub := (load(STASIS_HUB) as PackedScene).instantiate() as StasisHub
	hub.hub_reason = reason
	hub.run_count = run_count
	hub.last_death_depth = last_death_depth
	hub.last_death_cause = last_death_cause
	hub.departure_requested.connect(_depart_from_hub.bind(hub), CONNECT_DEFERRED)
	hub.title_requested.connect(return_to_title, CONNECT_DEFERRED)
	_clear_mind_dust()
	_rewarded_boss_dust.clear()
	_install_noncombat_scene(hub)

func _depart_from_hub(hub: StasisHub) -> void:
	if hub != get_tree().current_scene:
		return
	if not begin_run():
		hub.allow_departure_retry()
		return
	suppress_entry_history_voice = hub.hub_reason == "post_death"
	prepare_departure()
	_transitioning = true
	_load_current(_epoch, true)

func return_to_title() -> void:
	flush_pending_bounties()
	if (_dead or completed) and not settle_rewards():
		return
	if active and not _dead and not completed and not _flush_pending_checkpoint():
		return
	if not pending_bounty_claims.is_empty() and active and not _dead and not completed:
		_checkpoint_active_run()
	var title := (load(TITLE_ENTRY) as PackedScene).instantiate()
	title.set("allow_cli_bypass", false)
	_install_noncombat_scene(title)

func _install_noncombat_scene(next: Node) -> void:
	HitStop.restore()
	Engine.time_scale = 1.0
	var tree := get_tree()
	var previous := tree.current_scene
	active = false
	_dead = false
	_transitioning = false
	current_stage = null
	_epoch += 1
	tree.paused = false
	tree.root.add_child(next)
	tree.current_scene = next
	if is_instance_valid(previous):
		previous.queue_free()
	changed.emit()

func record_death(cause: StringName) -> void:
	if not active or _dead or completed:
		return
	_dead = true
	_transitioning = false
	last_death_depth = mini(floor_index+1,4)
	last_death_cause = cause
	if current_realm() >= 0:
		MetaProgression.record_archive(current_realm())
	MetaProgression.record_death_for_keepsakes()
	if settle_rewards() and not run_id.is_empty():
		_pending_checkpoint.clear()
		MetaProgression.clear_active_run()
	_clear_mind_dust()
	boon_levels.clear()
	_rewarded_boss_dust.clear()
	run_failed.emit(last_death_depth,cause)
	changed.emit()

func _unhandled_input(_event: InputEvent) -> void:
	pass

func restart() -> void:
	if not _dead or completed:
		return
	if not begin_run():
		return
	prepare_departure()
	_transitioning = true
	_load_current.call_deferred(_epoch)

func finish_campaign() -> void:
	if active and not run_id.is_empty():
		_try_claim_heat_bounty("pride")
		MetaProgression.record_archive(-1,false,true)
	if settle_rewards() and not run_id.is_empty():
		MetaProgression.clear_active_run()
	_clear_mind_dust()
	boon_levels.clear()
	_rewarded_boss_dust.clear()
	completed = true
	active = false
	_dead = false
	_epoch += 1
	changed.emit()
