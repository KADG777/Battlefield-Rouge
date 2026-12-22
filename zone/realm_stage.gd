class_name RealmStage
extends Node3D
## A self-contained room. The run controller injects state and handles campaign exits.
signal stage_cleared(stage: RealmStage)
signal combat_room_cleared(stage: RealmStage, payload: Dictionary)
signal orb_materializing(stage: RealmStage, orb: TalentOrb, spawn_info: Dictionary)
signal entry_combat_started(stage: RealmStage)
signal enemy_defeated(stage: RealmStage, actor: Enemy)
signal realm_defeated(stage: RealmStage)
signal exit_requested(stage: RealmStage, chosen_door: Dictionary)
signal exit_doors_unlocked(stage: RealmStage, doors: Array[Dictionary])
signal reward_selected(stage: RealmStage, card: BoonData)
signal room_reward_granted(stage: RealmStage, reward_type: int, payload: Dictionary)
signal special_reward_requested(stage: RealmStage, reward_type: int, room_context: Dictionary)
signal resonance_requested(stage: RealmStage, offers: Array[BoonData], title: String)
signal resonance_upgraded(stage: RealmStage, card: BoonData, from_level: int, to_level: int)
signal resonance_fallback_granted(stage: RealmStage, reward_kind: StringName, amount: int, message: String)
signal reroll_spent(stage: RealmStage)
signal door_rerolled(stage: RealmStage, door_index: int, new_door: Dictionary)
signal shop_rerolled(stage: RealmStage, reroll_count: int)
signal boon_renounced(stage: RealmStage, reward: Dictionary)
signal player_fallen(stage: RealmStage, cause: StringName)
signal retry_requested(stage: RealmStage)
signal hub_requested(stage: RealmStage)
signal title_requested(stage: RealmStage)
signal wave_spawned(stage: RealmStage, wave_index: int, total_waves: int)
signal rest_healed(stage: RealmStage, amount: float)
signal shop_item_purchased(stage: RealmStage, slot_index: int, item_kind: int, price: int, payload: Dictionary)
signal shop_purchase_failed(stage: RealmStage, slot_index: int, title: String, price: int, current_dust: int)
signal shop_transaction_settled(stage: RealmStage)
signal rift_portal_entered(stage: RealmStage)
signal rift_entry_rejected(stage: RealmStage, message: String)
signal rift_picker_requested(stage: RealmStage, offers: Array[Dictionary], rerolls: int, title: String)
signal rift_offer_accepted(stage: RealmStage, entry: Dictionary)
signal hammer_requested(stage: RealmStage, offers: Array[WeaponHammerCatalog.HammerSpec], weapon_id: String, equipped_hammers: Array[String], title: String)
signal hammer_selected(stage: RealmStage, hammer_id: String)
signal hammer_fallback_granted(stage: RealmStage, amount: int, message: String)
signal keepsake_box_open_requested(stage: RealmStage)
signal keepsake_swap_requested(stage: RealmStage, new_keepsake_id: String)
@export_range(0,3) var realm: int = 0
@export var room_index: int = 0
@export var boss_room := false
## 首领房入场侧：0 正面门扉，1 侧翼（「首领侧门」从竞技场侧后方入场并面向首领）。
@export var boss_entry_side := 0
## 「直闯首领」跳过休息房：击败首领并拾取碎片后额外给一次心智共振升级机会（每次检查点只发一次）。
@export var boss_direct_bonus := false
## The pre-boss sanctuary: no enemies, an open boss gate and a single full heal.
@export var rest_room := false
## Crown Supply Shop room: quiet sanctuary with 3 interactive supply pedestals and open exits.
@export var shop_room := false
## Subconscious Rift transition room: quiet shattered-mirror chamber with 3-pick-1 Rift contract.
@export var rift_room := false
## When true on a combat room, tears open a ground Subconscious Rift portal.
@export var rift_portal_enabled := false
@export var room_type: String = "combat"
@export var is_miniboss := false
@export var campaign := false
## Damage multiplier. Kept under the historical name so standing callers work.
@export var difficulty_multiplier := 1.0
## Health multiplier, split out of the old single scalar.
@export var hp_multiplier := 1.0
## Enemy tempo multiplier: attack cooldowns and windups tighten with depth.
@export var tempo_multiplier := 1.0
## True when tempo_multiplier already carries the lost-Sloth haste because the
## run director folded it in before this room was installed.
@export var tempo_includes_sloth_haste := false
const SLOTH_HASTE := 0.12
const REALMS := ["sloth","fear","wrath","sorrow"]
const TITLES := ["怠惰 · 凝滞庭院","恐惧 · 破碎长廊","愤怒 · 焦灼竞技场","悲伤 · 泪海"]
const BOSSES := ["sloth_colossus","fear_oculus","wrath_spire","sorrow_monolith"]
const ESCORT_SCENES := [
	"res://actors/enemy/sloth/sloth_enemy.tscn",
	"res://actors/enemy/fear/fear_realm_enemy.tscn",
	"res://actors/enemy/wrath/wrath_realm_enemy.tscn",
	"res://actors/enemy/sorrow/sorrow_realm_enemy.tscn",
]
const SHARD := preload("res://zone/psyche_shard_pickup.tscn")
const PLAYER := preload("res://actors/player/player.tscn")
const PICKER := preload("res://ui/boon_picker/boon_picker.tscn")
const DOOR_MARKER := preload("res://zone/door/door_reward_marker.tscn")
const ORB_SPAWN_PRISM_SHADER := preload("res://assets/materials/orb_spawn_prism.gdshader")
const CLEAR_HITSTOP_HOLD_DURATION := 0.18
const CLEAR_HITSTOP_SLOWMO_DURATION := 0.45
const CLEAR_HITSTOP_RELEASE_DURATION := 0.32
const CLEAR_HITSTOP_DURATION := 0.95
const MINIBOSS_CLEAR_HITSTOP_HOLD_DURATION := 0.24
const MINIBOSS_CLEAR_HITSTOP_SLOWMO_DURATION := 0.62
const MINIBOSS_CLEAR_HITSTOP_RELEASE_DURATION := 0.38
const MINIBOSS_CLEAR_HITSTOP_DURATION := 1.24
const BOSS_CLEAR_HITSTOP_HOLD_DURATION := 0.32
const BOSS_CLEAR_HITSTOP_SLOWMO_DURATION := 0.84
const BOSS_CLEAR_HITSTOP_RELEASE_DURATION := 0.46
const BOSS_CLEAR_HITSTOP_DURATION := 1.62
const CLEAR_HITSTOP_SCALE := 0.015
const MINIBOSS_CLEAR_HITSTOP_SCALE := 0.012
const BOSS_CLEAR_HITSTOP_SCALE := 0.008

enum ClearTier {
	COMBAT = 0,
	MINIBOSS = 1,
	BOSS = 2,
}

const CLEAR_PROFILES := {
	ClearTier.COMBAT: {
		"priority": 1,
		"hold_duration": CLEAR_HITSTOP_HOLD_DURATION,
		"hold_scale": CLEAR_HITSTOP_SCALE,
		"slowmo_duration": CLEAR_HITSTOP_SLOWMO_DURATION,
		"slowmo_start_scale": 0.07,
		"slowmo_end_scale": 0.22,
		"release_duration": CLEAR_HITSTOP_RELEASE_DURATION,
		"release_start_scale": 0.22,
		"total_duration": CLEAR_HITSTOP_DURATION,
		"shake_degrees": 1.65,
		"shake_duration": 0.28,
		"fov_punch": -0.085,
		"camera_duration": CLEAR_HITSTOP_DURATION,
		"pulse_duration": CLEAR_HITSTOP_DURATION,
		"pulse_hold_ratio": 0.19,
		"pulse_slowmo_ratio": 0.66,
		"pulse_peak": 1.05,
		"muffle_cutoff_hz": 820.0,
	},
	ClearTier.MINIBOSS: {
		"priority": 2,
		"hold_duration": MINIBOSS_CLEAR_HITSTOP_HOLD_DURATION,
		"hold_scale": MINIBOSS_CLEAR_HITSTOP_SCALE,
		"slowmo_duration": MINIBOSS_CLEAR_HITSTOP_SLOWMO_DURATION,
		"slowmo_start_scale": 0.055,
		"slowmo_end_scale": 0.19,
		"release_duration": MINIBOSS_CLEAR_HITSTOP_RELEASE_DURATION,
		"release_start_scale": 0.19,
		"total_duration": MINIBOSS_CLEAR_HITSTOP_DURATION,
		"shake_degrees": 2.20,
		"shake_duration": 0.34,
		"fov_punch": -0.115,
		"camera_duration": MINIBOSS_CLEAR_HITSTOP_DURATION,
		"pulse_duration": MINIBOSS_CLEAR_HITSTOP_DURATION,
		"pulse_hold_ratio": 0.19,
		"pulse_slowmo_ratio": 0.69,
		"pulse_peak": 1.22,
		"muffle_cutoff_hz": 720.0,
	},
	ClearTier.BOSS: {
		"priority": 3,
		"hold_duration": BOSS_CLEAR_HITSTOP_HOLD_DURATION,
		"hold_scale": BOSS_CLEAR_HITSTOP_SCALE,
		"slowmo_duration": BOSS_CLEAR_HITSTOP_SLOWMO_DURATION,
		"slowmo_start_scale": 0.04,
		"slowmo_end_scale": 0.16,
		"release_duration": BOSS_CLEAR_HITSTOP_RELEASE_DURATION,
		"release_start_scale": 0.16,
		"total_duration": BOSS_CLEAR_HITSTOP_DURATION,
		"shake_degrees": 2.85,
		"shake_duration": 0.42,
		"fov_punch": -0.145,
		"camera_duration": BOSS_CLEAR_HITSTOP_DURATION,
		"pulse_duration": BOSS_CLEAR_HITSTOP_DURATION,
		"pulse_hold_ratio": 0.20,
		"pulse_slowmo_ratio": 0.72,
		"pulse_peak": 1.40,
		"muffle_cutoff_hz": 640.0,
	},
}
const ORB_ARRIVAL_PIECE_STEP := 0.008
const ORB_ARRIVAL_REVEAL := 0.28
const ORB_ARRIVAL_ASSEMBLE_DELAY := 0.14
const ORB_ARRIVAL_ASSEMBLE_TIME := 0.82
const ORB_ARRIVAL_RISE_DROP := 0.84
const ORB_ARRIVAL_RISE_TIME := 1.05

enum OrbSpawnState {
	NONE,
	IMPACT_HOLD,
	MATERIALIZING,
	READY,
	CLAIMED,
}

enum OrbRole {
	NONE,
	ENTRY,
	CLEAR,
}
const RESONANCE_FALLBACK_DUST := 60
const RESONANCE_FALLBACK_HEALTH := 25.0
const VITALITY_REWARD_HEALTH := 25.0
const DUST_DOOR_REWARD := 100
const EXIT_INTERACT_RANGE := 3.0
const TWO_DOOR_OFFSETS: Array[float] = [-4.2, 4.2]
const THREE_DOOR_OFFSETS: Array[float] = [-5.6, 0.0, 5.6]
const SHOP_PEDESTAL_OFFSETS: Array[Vector3] = [
	Vector3(-3.6, 0.0, -0.4),
	Vector3(0.0, 0.0, -1.0),
	Vector3(3.6, 0.0, -0.4),
]
## Optional room reward override (-1 = default realm boon offer; e.g. DoorRewardMarker.Reward.RESONANCE).
@export var room_reward: int = -1
var player: Player
var geometry: Node3D
var enemies: Array[Enemy] = []
var boss: Enemy
var boss_escorts: Array[Enemy] = []
var boss_drop_position := Vector3.ZERO
var shard: PsycheShardPickup
var boss_defeated := false
var _boss_impact_holding := false
var hud: RealmHUD
var selection: RewardPicker
var resonance_selection: RewardPicker
var hammer_selection: RewardPicker
var rift_selection: Node
var rift_portal: RiftPortal
var _rift_portal_ground_pending := false
var _rift_portal_ground_wait_frames := 0
var rift_portal_spawn_info: Dictionary = {}
var rift_reward_claimed := false
var rift_reroll_count := 0
var _rift_entry_rollback_hp := -1.0
var active_keepsake_id: String = KeepsakeCatalog.DEFAULT_KEEPSAKE_ID
class EdictTimerDriver extends Node:
	var host: RealmStage

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _physics_process(_delta: float) -> void:
		if is_instance_valid(host):
			host._step_edict_floor_timer()


var keepsake_free_rift := false
var keepsake_rift_rarity_bonus := 0.0
## M5-1 Edicts of Perfection runtime contract & per-floor SimClock timer.
var edict_snapshot: Dictionary = {}
var floor_timer_remaining: float = -1.0
var extreme_measures_rank: int = 0
var floor_timer: EdictFloorTimer
var edict_overlay: EdictRunOverlay
var _edict_timer_driver: EdictTimerDriver
var keepsake_sin_rare_bonus: Dictionary = {}
var boss_keepsake_swap_available := true
var keepsake_box: KeepsakeBox
var keepsake_selection: Node
var _focused_interact: Dictionary = InteractFocus.empty_result()
var _room_player_damaged := false
var reward_marker: DoorRewardMarker
var _fallback_vitality_bonus := 0.0
var _vitality_bonus := 0.0
var gate: Node3D
var _sealed_gate: Node3D
var _exit_anchor := Vector3(0, 0, -20)
var exit_door_options: Array[Dictionary] = []
var exit_door_nodes: Array[Node3D] = []
var exit_door_entries: Array[Dictionary] = []
var chosen_door: Dictionary = {}
var chosen_door_index := -1
var special_reward_handler: Callable = Callable()
var shop_pedestals: Array[ShopPedestal] = []
var shop_purchased_slots: Array[int] = []
var shop_offer_options: Dictionary = {}
var miniboss_champion: Enemy
var pending_resonance_delta := 1
var _reward_sin_filter := -1
var _reward_min_rarity: int = BoonData.Rarity.COMMON
var _reward_epic_weight_mult: int = 1
var cleared := false
var exit_ready := false
var transitioning := false
var fallen := false
var death_shatter: PlayerDeathShatter
## In-combat talent/keepsake revival cinematic (death shatter -> reassembly).
var revive_sequence: PlayerReviveSequence
var _revive_prev_mouse_mode := Input.MOUSE_MODE_CAPTURED
var _death_hub_routed := false
var rest_used := false
var _floor_has_rest := true
const REST_INTERACT_RANGE := 3.2
const REST_HEAL_FRACTION := 0.50
var depth := 0
var deprivations: Array[int] = []
var saved_shards: Array[int] = []
var saved_hp := -1.0
var saved_boons: Array = []
var saved_boon_levels: Dictionary = {}
var _offer_rng := RandomNumberGenerator.new()
const NAV_REBAKE_COOLDOWN := 0.35
const GROUND_BOSS_CAPSULE_RADII := {
	"sloth_colossus": 1.6,
	"wrath_spire": 1.3,
	"sorrow_monolith": 1.18,
}
var _region: NavigationRegion3D
var _nav_regions: Array[NavigationRegion3D] = []
var _dirty_nav_regions: Array[NavigationRegion3D] = []
var _standard_nav_map: RID = RID()
var _standard_nav_links: Array[NavigationLink3D] = []
var _boss_region: NavigationRegion3D
var _boss_nav_map: RID = RID()
var _steering_serial := 0
var _firing_board := FiringPositionBoard.new()
var _tactical_queries := TacticalQuery3D.new(2, 16)
var _attack_tokens := AttackTokenPool.new(2)
var _cover_points: Array[CoverPoint] = []
var _vantage_points: Array[Node3D] = []
var _nav_rebake_dirty := false
var _nav_rebake_cooldown := 0.0
var _sealed_portal: ObsidianAstrolabePortal
var _gate_label: Label3D
var _sealed_gate_label: Label3D
var run_seed := 13800
var rerolls_remaining := 2
var door_rerolls_remaining := 0
var room_door_reroll_count := 0
var shop_reroll_count := 0
var _resonance_offer: Array[BoonData] = []
var _renunciation_hp_bonus := 0.0
## Injected by the run director when resuming a run whose opening three-card
## choice was already taken: the room must not offer the same gift again.
var skip_entry_reward := false
var _reward_context := ""
var _reward_offer: Array[BoonData] = []
## True when a stage wired before the vector split only set the legacy scalar
## and never injected health or tempo. Those stages scaled health with it.
var _legacy_scalar_scaling := false
var _encounter: RealmEncounter
var _waves_spawned := 0
var _kiln_route: WrathRealm
var _yard_route: SlothRealm
var _court_route: SorrowRealm
var _crossing_route: FearRealm
## The reclaimed-talent orb that rises in front of the player once a combat room
## is clear. The player walks up and presses interact to open the reward offer.
var talent_orb: TalentOrb
var orb_spawn_state: OrbSpawnState = OrbSpawnState.NONE
var orb_role: OrbRole = OrbRole.NONE
var awaiting_entry_boon := false
var last_orb_spawn_info: Dictionary = {}
var _orb_ready := false
var _last_enemy_kill_pos := Vector3.ZERO
var _has_last_enemy_kill_pos := false
var _arrival_vfx_root: Node3D
var _arrival_tween: Tween
var _arrival_core_tween: Tween
var _prepared_orb: TalentOrb
var _prepared_picker: BoonPicker
static var _orb_sigil_mesh: QuadMesh
static var _orb_prism_mesh: CylinderMesh


class RewardShaderWarmup extends Node3D:
	var _frames := 0

	func _process(_delta: float) -> void:
		_frames += 1
		if _frames >= 4:
			queue_free()

func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

func configure_run(value_depth: int, values: Array[int], shards: Array[int], hp: float, boons: Array, levels: Dictionary = {}) -> void:
	depth = maxi(0,value_depth)
	deprivations.assign(values)
	_floor_has_rest = rest_room or not deprivations.has(PsycheFragments.SLOTH)
	saved_shards.assign(shards)
	saved_hp = hp
	saved_boons = boons.duplicate()
	saved_boon_levels = levels.duplicate(true)
	if is_node_ready():
		_apply_run()


func set_room_reward(reward: DoorRewardMarker.Reward) -> void:
	room_reward = int(reward)
	if is_instance_valid(reward_marker):
		reward_marker.reward = reward
		reward_marker.hint = _orb_marker_hint(int(reward))
	if is_instance_valid(talent_orb):
		talent_orb.set_accent(DoorRewardMarker.color_for(int(reward)))


func configure_exit_doors(options: Array[Dictionary]) -> void:
	exit_door_options.clear()
	var seen_rewards: Dictionary = {}
	for raw in options:
		if exit_door_options.size() >= 3:
			break
		var entry := raw.duplicate(true)
		var reward_val := int(entry.get("reward_type", -1))
		if reward_val >= 0:
			if seen_rewards.has(reward_val):
				continue
			seen_rewards[reward_val] = true
		entry["index"] = exit_door_options.size()
		if not entry.has("room_type"):
			entry["room_type"] = "combat"
		if not entry.has("reward_type"):
			entry["reward_type"] = -1
		if not entry.has("is_miniboss"):
			entry["is_miniboss"] = false
		exit_door_options.append(entry)
	if is_node_ready() and exit_ready and not transitioning:
		_unlock_gate()


func _orb_marker_hint(reward_val: int) -> String:
	var key := KeyHint.of("interact")
	match reward_val:
		DoorRewardMarker.Reward.RESONANCE:
			return "按 %s 开启心智共振" % key
		DoorRewardMarker.Reward.VITALITY:
			return "按 %s 意志扩容 (+25 生命)" % key
		DoorRewardMarker.Reward.MIND_DUST:
			return "按 %s 收取思绪尘 (+100)" % key
		DoorRewardMarker.Reward.PRIDE:
			return "按 %s 领取皇冠律令" % key
		DoorRewardMarker.Reward.RIFT:
			return "按 %s 触碰潜意识裂隙" % key
		DoorRewardMarker.Reward.HAMMER:
			return "按 %s 领取认知重铸锤" % key
		_:
			return "按 %s 领取门扉馈赠" % key

func _ready() -> void:
	set_physics_process(false)
	_floor_has_rest = rest_room or not deprivations.has(PsycheFragments.SLOTH)
	_legacy_scalar_scaling = is_equal_approx(hp_multiplier,1.0) \
		and is_equal_approx(tempo_multiplier,1.0) \
		and not is_equal_approx(difficulty_multiplier,1.0)
	CrystalBurst.prepare(self)
	BoonCatalog.all()
	SimClock.restart()
	seed(run_seed + realm*100 + room_index + depth*1000)
	_offer_rng.seed = run_seed + 16338 + realm*100 + room_index + depth*1000
	geometry = get_node_or_null("Geometry") as Node3D
	if geometry == null and (rest_room or shop_room):
		var sanctuary := RestSanctuary.new()
		sanctuary.name = "Geometry"
		sanctuary.realm = realm
		sanctuary.boss_arena = false
		add_child(sanctuary)
		geometry = sanctuary
	if not (geometry and geometry.has_method("provides_stage_lighting") and geometry.call("provides_stage_lighting")):
		_build_world()
	if geometry == null:
		var provider := "res://environments/%s/realm.gd" % REALMS[realm]
		if not ResourceLoader.exists(provider):
			push_error("Missing realm geometry: " + provider)
			return
		geometry = load(provider).new()
		geometry.name = "Geometry"
		geometry.set("boss_arena",boss_room)
		add_child(geometry)
	player = get_node_or_null("Player") as Player
	if player == null:
		player = PLAYER.instantiate()
		player.name = "Player"
		player.position = Vector3(0,0.1,16)
		add_child(player)
	if geometry.has_method("player_spawn"):
		player.position = geometry.call("player_spawn") + Vector3.UP*0.1
	if boss_room and boss_entry_side > 0:
		_apply_boss_side_entry.call_deferred()
	if geometry.has_method("set_player"):
		geometry.call("set_player",player)
	if geometry is SorrowRealm:
		(geometry as SorrowRealm).start_whirlpools(run_seed, room_index)
	_apply_run()
	_room_player_damaged = false
	player.health.died.connect(_on_player_died)
	if not player.health.death_prevented.is_connected(_on_lethal_prevented):
		player.health.death_prevented.connect(_on_lethal_prevented)
	if not player.health.damaged.is_connected(_on_player_damaged):
		player.health.damaged.connect(_on_player_damaged)
	if not player.boons.rift_changed.is_connected(_sync_warnings):
		player.boons.rift_changed.connect(_sync_warnings)
	# Place static stage props (gate, shop pedestals, rift altar) before baking NavMesh
	# so Jolt colliders and transforms are registered before Recast voxelization.
	_build_gate()
	if shop_room:
		if geometry != null and geometry.has_method("set_shop_mode"):
			geometry.call("set_shop_mode", true)
		_build_shop_pedestals()
	elif rift_room:
		if geometry != null and geometry.has_method("set_rift_mode"):
			geometry.call("set_rift_mode", true)
		_build_rift_altar()
	_bake_navigation()
	_collect_tactical_points()
	_tactical_queries.on_enqueued = Callable(self, "_wake_for_tactical_query")
	var boss_already_cleared := boss_room and saved_shards.has(realm)
	var use_entry_orb := _should_use_entry_orb()
	if use_entry_orb:
		awaiting_entry_boon = true
	elif not rest_room and not shop_room and not rift_room and not boss_already_cleared:
		_spawn_encounter()
	if boss_already_cleared:
		boss_defeated = true
		cleared = true
		_unlock_gate("前往下一领域")
	elif rest_room:
		# A sanctuary is already "cleared": its boss door opens on arrival and
		# no waves, reward orb or encounter bookkeeping ever starts.
		cleared = true
		_unlock_gate("首领门扉\n靠近后按 %s 进入" % KeyHint.of("interact"))
	elif shop_room:
		# Crown Supply Shop: quiet sanctuary with 3 black-gold supply pedestals
		# and immediately unlocked exits to the next room.
		cleared = true
		set_physics_process(true)
		special_reward_requested.emit(self, int(DoorRewardMarker.Reward.SHOP), {
			"realm": realm,
			"depth": depth,
			"room_index": room_index,
			"shop_room": true,
		})
		if special_reward_handler.is_valid():
			special_reward_handler.call(self, int(DoorRewardMarker.Reward.SHOP))
		_unlock_gate()
	elif rift_room:
		# Quiet shattered-mirror Rift transition room: zero enemies, never ticks curses,
		# unlocks single return exit door once the 3-pick-1 Rift contract is selected.
		cleared = true
		set_physics_process(true)
		if rift_reward_claimed:
			_unlock_gate("归返主线门扉\n靠近后按 %s 返回" % KeyHint.of("interact"))
	if not rift_room and not boss_room and rift_portal_enabled:
		_build_floor_rift_portal()
		set_physics_process(true)
	hud = RealmHUD.new()
	hud.name = "RealmHUD"
	hud.stage = self
	add_child(hud)
	_setup_edict_runtime()
	get_tree().paused = false
	_install_audio()
	if not boss_room and not rest_room and not shop_room and not rift_room:
		_prepare_room_rewards()
	# Opening boon arrives as a physical TalentOrb in front of the player instead
	# of an immediate modal popup. Enemies only spawn after the player interacts
	# with the orb and confirms their starting boon.
	if use_entry_orb:
		_spawn_entry_talent_orb.call_deferred()

func _install_audio() -> void:
	var path := "res://audio/realms/%s_audio_director.gd" % REALMS[realm]
	var audio := load(path).new() as RealmAudioDirector if ResourceLoader.exists(path) else RealmAudioDirector.new()
	audio.name = "RealmAudio"
	audio.setup(self)
	add_child(audio)

func _apply_run() -> void:
	player.boons.restore(saved_boons, saved_boon_levels)
	player.fragments.configure_deprivation(deprivations)
	player.fragments.restore(saved_shards)
	if saved_hp >= 0:
		player.health.health = clampf(saved_hp,1.0,player.health.max_health)
	if geometry.has_method("set_deprivation"):
		geometry.call("set_deprivation",deprivations.has(realm))
	_sync_warnings()
	# 恐惧关开局给三秒喘息：凝视者的锁定线还没扫到你，不能一进房间就被翻方向。
	if REALMS[realm] == "fear":
		player.realm_effects.panic_immunity = maxf(player.realm_effects.panic_immunity, 3.0)
	var audio := get_node_or_null("RealmAudio") as RealmAudioDirector
	if audio != null:
		audio.set_deprived(deprivations.has(realm))
	for actor in enemies:
		_apply_actor_deprivation(actor)
	_refresh_enemy_tempo()

## Runs after deprivations change: tighten or relax the living actors without
## touching their health again.
func _refresh_enemy_tempo() -> void:
	var tempo := _effective_tempo()
	for actor in enemies:
		if is_instance_valid(actor) and not actor.health.is_dead():
			actor.set_realm_tempo(tempo)

func _effective_tempo() -> float:
	_fold_sloth_haste()
	return maxf(0.25,tempo_multiplier)

## A boss killed inside this room adds the Sloth haste here. When the run
## director already included it, the flag keeps it from stacking twice.
func _fold_sloth_haste() -> void:
	if not campaign:
		return
	var has_sloth := deprivations.has(0)
	if has_sloth and not tempo_includes_sloth_haste:
		tempo_multiplier += SLOTH_HASTE
		tempo_includes_sloth_haste = true
	elif not has_sloth and tempo_includes_sloth_haste:
		tempo_multiplier = maxf(0.25,tempo_multiplier - SLOTH_HASTE)
		tempo_includes_sloth_haste = false

func _effective_warnings_enabled() -> bool:
	if deprivations.has(1):
		return false
	if is_instance_valid(player) and player.boons != null and player.boons.hides_enemy_warnings():
		return false
	return true


func _sync_warnings() -> void:
	var allowed := _effective_warnings_enabled()
	if is_instance_valid(player) and player.realm_effects != null:
		player.realm_effects.warnings_enabled = allowed
	for actor in enemies:
		if is_instance_valid(actor) and "warnings_enabled" in actor:
			actor.set("warnings_enabled", allowed)


func _apply_actor_deprivation(actor: Enemy) -> void:
	if "warnings_enabled" in actor:
		actor.set("warnings_enabled", _effective_warnings_enabled())
	if actor.has_method("set_ordinary_impacts_enabled"):
		actor.call("set_ordinary_impacts_enabled",not deprivations.has(2))
	elif "ordinary_impacts_enabled" in actor:
		actor.set("ordinary_impacts_enabled",not deprivations.has(2))

## Production run wiring always injects the depth vector; deeper floors carry
## a health or damage scale. Tempo is excluded because the Sloth haste fold
## mutates it before encounters spawn. Unwired campaign stages keep the
## authored single wave.
func _multi_wave_enabled() -> bool:
	if not campaign or boss_room or _legacy_scalar_scaling:
		return false
	return depth == 0 or not is_equal_approx(hp_multiplier,1.0) \
		or not is_equal_approx(difficulty_multiplier,1.0)

func _spawn_encounter() -> void:
	if boss_room:
		_spawn_boss()
		return
	var encounter_room := room_index % 2
	if is_miniboss:
		_encounter = RealmEncounter.new(depth, encounter_room, StringName(REALMS[realm]), true, _edict_elite_quota_multiplier())
		_spawn_wave(0)
		return
	var crossing := geometry as FearRealm
	if crossing != null and crossing.broken_crossing:
		_crossing_route = crossing
		_encounter = RealmEncounter.new(depth, 1, &"fear", false, _edict_elite_quota_multiplier())
		_spawn_wave(0)
		set_physics_process(true)
		return
	var kiln := geometry as WrathRealm
	if kiln != null and (kiln.divided_kiln or kiln.furnace_terraces):
		_kiln_route = kiln
		var kiln_room := 1 if kiln.furnace_terraces else 0
		_encounter = RealmEncounter.new(depth, kiln_room, &"wrath", false, _edict_elite_quota_multiplier())
		_spawn_wave(0)
		set_physics_process(true)
		return
	var court := geometry as SorrowRealm
	if court != null and court.ordinary_layout > 0:
		_court_route = court
		_encounter = RealmEncounter.new(depth, court.ordinary_layout - 1, &"sorrow", false, _edict_elite_quota_multiplier())
		_spawn_wave(0)
		set_physics_process(true)
		return
	if geometry is SlothRealm or _multi_wave_enabled():
		if _has_counterweight_yard():
			_yard_route = geometry as SlothRealm
			set_physics_process(true)
		_encounter = RealmEncounter.new(depth, encounter_room, StringName(REALMS[realm]), false, _edict_elite_quota_multiplier())
		_spawn_wave(0)
		return
	var path := "res://actors/enemy/%s/%s_realm_enemy.tscn" % [REALMS[realm],REALMS[realm]]
	if not ResourceLoader.exists(path):
		push_error("Missing realm enemy: " + path)
		return
	var points: Array = [Vector3(-8,0.1,3),Vector3(8,0.1,-4),Vector3(0,0.1,-12),Vector3(-11,0.1,-12),Vector3(11,0.1,-14)]
	if geometry.has_method("spawn_points"):
		points = geometry.call("spawn_points")
	if geometry is FearRealm:
		points = points.slice(0,4)
	var count := mini(points.size(),3 if room_index == 0 else 5)
	for i in count:
		var actor := (load(path) as PackedScene).instantiate() as Enemy
		if actor is WrathRealmEnemy and room_index == 1 and i == 3:
			actor.variant = WrathRealmEnemy.Variant.READER
		else:
			actor.set("variant",i%3)
		actor.position = points[i]
		if "opening_delay" in actor:
			actor.set("opening_delay",WAVE0_OPENING_DELAY_BASE + i*WAVE0_OPENING_DELAY_STEP)
		if "arena" in actor:
			actor.set("arena",geometry)
		add_child(actor)
		_register_actor(actor)
	if realm == 1:
		var reaper := preload("res://actors/enemy/fear/fear_reaper.tscn").instantiate() as FearReaper
		reaper.position = Vector3(7,0.05,-8) if room_index == 0 else Vector3(-9.8,1.25,0)
		reaper.opening_delay = WAVE0_OPENING_DELAY_BASE + count*WAVE0_OPENING_DELAY_STEP
		add_child(reaper)
		_register_actor(reaper)

const WAVE0_MIN_SAFE_DISTANCE := 15.0
const WAVE0_OPENING_DELAY_BASE := 1.45
const WAVE0_OPENING_DELAY_STEP := 0.35
const REINFORCEMENT_OPENING_DELAY_BASE := 0.60
const REINFORCEMENT_OPENING_DELAY_STEP := 0.20

func current_wave() -> int:
	return maxi(1,_waves_spawned)

func total_waves() -> int:
	return _encounter.wave_count() if _encounter != null else 1

func has_pending_waves() -> bool:
	return _encounter != null and _waves_spawned < _encounter.wave_count()

func remaining_encounter_enemies() -> int:
	var total := living_enemies()
	if _encounter != null:
		for index in range(_waves_spawned,_encounter.wave_count()):
			total += _encounter.wave_size(index)
	return total

func _spawn_wave(wave_index: int) -> void:
	var slots := _encounter.wave_slots(wave_index)
	var pool_count := 0
	for slot in slots:
		if slot.type != &"sloth_charge_mage":
			pool_count += 1
	var pool_points := _wave_points(wave_index,pool_count)
	var points := _assign_wave_points(slots,pool_points,wave_index)
	for i in slots.size():
		var actor := _instantiate_slot(slots[i])
		actor.position = points[i]
		if is_instance_valid(_kiln_route) and actor is WrathRealmEnemy:
			var guard := actor as WrathRealmEnemy
			guard.shield_standoff_requires_sight = true
			guard.use_slag_boundary = _kiln_route.furnace_terraces or _kiln_route.lava_pools != null
		var opening := (WAVE0_OPENING_DELAY_BASE + i*WAVE0_OPENING_DELAY_STEP) if wave_index == 0 \
			else (REINFORCEMENT_OPENING_DELAY_BASE + i*REINFORCEMENT_OPENING_DELAY_STEP)
		if actor is SlothEnemy:
			(actor as SlothEnemy).opening_delay = opening
		elif "opening_delay" in actor:
			actor.set("opening_delay",opening)
		if "arena" in actor:
			actor.set("arena",geometry)
		add_child(actor)
		_register_actor(actor)
		if bool(slots[i].get("miniboss", false)):
			actor.apply_miniboss_elite(str(slots[i].get("miniboss_title", "")))
			miniboss_champion = actor
		elif bool(slots[i].get("elite", false)):
			var affix := _roll_elite_affix()
			actor.apply_elite(0.65, 1.25, 1.10, affix)
		if wave_index > 0:
			CrystalBurst.spawn(self,points[i] + Vector3.UP*1.1,realm,&"spawn")
	_waves_spawned = wave_index + 1
	wave_spawned.emit(self,_waves_spawned,total_waves())

func _instantiate_slot(slot: Dictionary) -> Enemy:
	match slot.type:
		&"fear_reaper":
			return preload("res://actors/enemy/fear/fear_reaper.tscn").instantiate() as FearReaper
		&"sloth_mire":
			return preload("res://actors/enemy/sloth/sloth_mire.tscn").instantiate() as SlothMire
		&"sloth_charge_mage":
			return preload("res://actors/enemy/sloth/sloth_charge_mage.tscn").instantiate() as SlothChargeMage
	if realm == 0:
		var guardian := preload("res://actors/enemy/sloth/sloth_enemy.tscn").instantiate() as SlothEnemy
		guardian.kind = slot.variant as int
		guardian.realm_encounter = true
		return guardian
	var path := "res://actors/enemy/%s/%s_realm_enemy.tscn" % [REALMS[realm],REALMS[realm]]
	var actor := (load(path) as PackedScene).instantiate() as Enemy
	actor.set("variant",slot.variant)
	return actor

func _wave_pool() -> Array[Vector3]:
	if geometry is SlothRealm:
		return (geometry as SlothRealm).wave_spawn_points()
	return geometry.call("spawn_points")

func _has_counterweight_yard() -> bool:
	return geometry is SlothRealm and (geometry as SlothRealm).counterweight_yard

func _wave_origin(wave_index: int) -> Vector3:
	if wave_index == 0 and is_instance_valid(geometry) and geometry.has_method("player_spawn"):
		return geometry.call("player_spawn")
	return to_local(player.global_position)

func _select_wave0_points(pool: Array[Vector3], count: int) -> Array[Vector3]:
	if count <= 0 or pool.is_empty():
		return []
	var origin := _wave_origin(0)
	var safe: Array[Vector3] = []
	var fallback: Array[Vector3] = []
	for point in pool:
		if _flat_distance(point,origin) >= WAVE0_MIN_SAFE_DISTANCE:
			safe.append(point)
		else:
			fallback.append(point)
	fallback.sort_custom(func(a: Vector3,b: Vector3) -> bool:
		var da := _flat_distance(a,origin)
		var db := _flat_distance(b,origin)
		if is_equal_approx(da,db):
			return a.x < b.x if not is_equal_approx(a.x,b.x) else a.z < b.z
		return da > db)
	var chosen: Array[Vector3] = []
	for group in [safe,fallback]:
		for point in group:
			if chosen.size() >= count:
				return chosen
			chosen.append(point)
	return chosen

func _slot_depth_priority(slot: Dictionary) -> int:
	var slot_type: StringName = slot.get("type", &"regular")
	var variant := int(slot.get("variant", 0))
	if slot_type == &"fear_reaper" or slot_type == &"sloth_mire":
		return 2
	if slot_type != &"regular":
		return 1
	match realm:
		1:
			if variant == FearRealmEnemy.Variant.WATCHER:
				return 3
			return 1 if variant == FearRealmEnemy.Variant.TREMBLER else 0
		2:
			return 3 if variant == WrathRealmEnemy.Variant.READER else 0
		3:
			if variant == 2 or variant == 3:
				return 2
			return 1 if variant == 0 else 0
		0:
			return 1 if variant != 0 else 0
	return 0

func _assign_wave_points(slots: Array[Dictionary], pool_points: Array[Vector3], wave_index: int) -> Array[Vector3]:
	var assigned: Array[Vector3] = []
	assigned.resize(slots.size())
	var assignable: Array[int] = []
	for i in slots.size():
		if slots[i].get("type", &"regular") == &"sloth_charge_mage" and geometry is SlothRealm:
			assigned[i] = (geometry as SlothRealm).charge_mage_spawn()
		else:
			assignable.append(i)
	if assignable.is_empty():
		return assigned
	var origin := _wave_origin(wave_index)
	var sorted_points: Array[Vector3] = pool_points.duplicate()
	var occluded_cache: Dictionary = {}
	if wave_index == 0 and is_instance_valid(player) and get_world_3d() != null:
		for p in sorted_points:
			occluded_cache[p] = _spawn_occluded(p)
	sorted_points.sort_custom(func(a: Vector3,b: Vector3) -> bool:
		var da := _flat_distance(a,origin)
		var db := _flat_distance(b,origin)
		if not is_equal_approx(da,db):
			return da > db
		var oa := bool(occluded_cache.get(a, false))
		var ob := bool(occluded_cache.get(b, false))
		if oa != ob:
			return oa
		return a.x < b.x if not is_equal_approx(a.x,b.x) else a.z < b.z)
	assignable.sort_custom(func(a: int,b: int) -> bool:
		var pa := _slot_depth_priority(slots[a])
		var pb := _slot_depth_priority(slots[b])
		return pa > pb if pa != pb else a < b)
	for rank in assignable.size():
		var slot_idx := assignable[rank]
		assigned[slot_idx] = sorted_points[rank] if rank < sorted_points.size() else origin
	return assigned

func _wave_points(wave_index: int, count: int) -> Array[Vector3]:
	if is_instance_valid(_crossing_route):
		var crossing_points := _crossing_route.crossing_points(wave_index, _crossing_route.to_local(player.global_position).x)
		return _select_wave0_points(crossing_points, count) if wave_index == 0 else _pick_reinforcement_points(count, crossing_points, true)
	if is_instance_valid(_court_route):
		var court_points := _court_route.court_wave_points(wave_index)
		return _select_wave0_points(court_points, count) if wave_index == 0 else _pick_reinforcement_points(count, court_points, true)
	if wave_index == 0:
		return _select_wave0_points(_wave_pool(),count)
	if is_instance_valid(_kiln_route):
		return _pick_reinforcement_points(count, _kiln_route.encounter_wave_points(wave_index), true)
	if _has_counterweight_yard():
		var yard := geometry as SlothRealm
		var pool := yard.middle_spawn_points() if wave_index == 1 else yard.rear_spawn_points()
		return _pick_reinforcement_points(count, pool, true)
	if geometry is SorrowRealm and (geometry as SorrowRealm).ordinary_layout == 2:
		# Miniboss escorts still arrive on kills, from the original rear positions.
		return _pick_reinforcement_points(count,(geometry as SorrowRealm).rear_spawn_points(),true)
	return _pick_reinforcement_points(count, _wave_pool())

## Deterministic selection: far unoccupied points first, then nearer free
## points, then occupied ones. Consumes no global RNG.
func _pick_reinforcement_points(count: int, pool: Array[Vector3], prefer_occluded := false) -> Array[Vector3]:
	var origin := to_local(player.global_position)
	var occluded: Array[Vector3] = []
	var far: Array[Vector3] = []
	var near: Array[Vector3] = []
	var occupied: Array[Vector3] = []
	for point in pool:
		if _point_occupied(point):
			occupied.append(point)
		elif _flat_distance(point,origin) >= 10.0:
			if prefer_occluded and _spawn_occluded(point):
				occluded.append(point)
			else:
				far.append(point)
		else:
			near.append(point)
	var chosen: Array[Vector3] = []
	for group in [occluded,far,near,occupied]:
		group.sort_custom(func(a: Vector3,b: Vector3) -> bool:
			var da := _flat_distance(a,origin)
			var db := _flat_distance(b,origin)
			if is_equal_approx(da,db):
				return a.x < b.x if not is_equal_approx(a.x,b.x) else a.z < b.z
			return da > db)
		for point in group:
			if chosen.size() >= count:
				return chosen
			chosen.append(point)
	return chosen

func _spawn_occluded(point: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 1.55,
		to_global(point) + Vector3.UP * 1.35, CollisionLayers.WORLD)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _flat_distance(a: Vector3,b: Vector3) -> float:
	return Vector2(a.x-b.x,a.z-b.z).length()

func _point_occupied(point: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.6
	capsule.height = 2.0
	query.shape = capsule
	query.transform = Transform3D(Basis.IDENTITY,to_global(point) + Vector3.UP*1.0)
	query.collision_mask = CollisionLayers.ENEMIES
	query.collide_with_bodies = true
	query.collide_with_areas = false
	return not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _spawn_boss() -> void:
	var path := "res://actors/boss/%s/%s.tscn" % [BOSSES[realm],BOSSES[realm]]
	if not ResourceLoader.exists(path):
		push_error("Missing realm boss: " + path)
		return
	boss = (load(path) as PackedScene).instantiate() as Enemy
	boss.name = "RealmBoss"
	boss.position = Vector3(0,0,-8)
	if "arena" in boss:
		boss.set("arena",geometry)
	add_child(boss)
	_register_actor(boss)
	if campaign and boss.has_signal("phase_changed"):
		boss.connect("phase_changed",Callable(self,"_on_boss_phase_changed"))
	var em_rank := get_extreme_measures_rank()
	if boss.has_method("apply_extreme_measures"):
		boss.call("apply_extreme_measures", em_rank)
	elif "extreme_measures_rank" in boss:
		boss.set("extreme_measures_rank", em_rank)

func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase != 2 or not campaign or not boss_room or fallen or boss_defeated:
		return
	if not boss_escorts.is_empty():
		return
	_spawn_boss_escorts()

## Two flank minions arrive the moment the campaign boss crosses half health.
## They are real registered enemies but never gate the boss-defeat settlement.
func _spawn_boss_escorts() -> void:
	var path: String = ESCORT_SCENES[realm]
	if not ResourceLoader.exists(path):
		return
	var to_player := player.global_position-boss.global_position
	to_player.y = 0.0
	if to_player.length() < 0.1:
		to_player = Vector3.FORWARD
	to_player = to_player.normalized()
	var side := to_player.cross(Vector3.UP).normalized()
	for i in 2:
		var actor := (load(path) as PackedScene).instantiate() as Enemy
		if actor is SlothEnemy:
			(actor as SlothEnemy).kind = SlothEnemy.Kind.LINGERER
			(actor as SlothEnemy).realm_encounter = true
		elif "variant" in actor:
			actor.set("variant",i%3)
		if "opening_delay" in actor:
			actor.set("opening_delay",0.5+i*0.2)
		if "arena" in actor:
			actor.set("arena",geometry)
		var desired := boss.global_position+side*(5.0 if i == 0 else -5.0)+to_player*2.0
		var landing := NavigationServer3D.map_get_closest_point(_region.get_navigation_map(),desired)
		actor.position = landing+Vector3.UP*0.1
		add_child(actor)
		_register_actor(actor)
		boss_escorts.append(actor)

func _clear_boss_escorts() -> void:
	for escort in boss_escorts:
		if is_instance_valid(escort) and not escort.health.is_dead():
			escort.health.apply_damage(escort.health.max_health+escort.health.shield_points+1.0,
				Hitbox.BodyPart.BODY,boss,{"true_damage":true,"allow_friendly_fire":true})
	boss_escorts.clear()

func _register_actor(actor: Enemy) -> void:
	var damage_scale := maxf(0.1,difficulty_multiplier)
	var hp_scale := maxf(0.1,hp_multiplier)
	var tempo_scale := _effective_tempo()
	if _legacy_scalar_scaling:
		hp_scale = damage_scale
	elif actor is FlawlessDoppelganger:
		# Pride is an independent endgame encounter and must never inherit Depth 3 4.5x scaling.
		hp_scale = 1.0
		damage_scale = 1.0
		tempo_scale = 1.0
	elif actor == boss and actor.is_boss and campaign and (
			not is_equal_approx(hp_multiplier, 1.0)
			or not is_equal_approx(difficulty_multiplier, 1.0)
			or not is_equal_approx(tempo_multiplier, 1.0)):
		hp_scale = maxf(0.1, RunDirector.boss_hp_scale(depth))
		damage_scale = maxf(0.1, RunDirector.boss_damage_scale(depth))
		tempo_scale = maxf(0.25, RunDirector.boss_tempo_scale(depth, deprivations))
	actor.apply_realm_scaling(hp_scale,damage_scale,tempo_scale)
	var edict_haste := float(edict_snapshot.get("enemy_tempo_mult", 1.0))
	if not is_equal_approx(edict_haste, 1.0) and actor.has_method("apply_edict_haste"):
		actor.apply_edict_haste(edict_haste)
	_apply_actor_deprivation(actor)
	if actor.has_method("set_steering_serial"):
		actor.set_steering_serial(_steering_serial)
		_steering_serial += 1
	if actor.has_method("bind_navigation_map"):
		var bound_map := get_navigation_map_for_actor(actor)
		actor.bind_navigation_map(bound_map)
		if bound_map.is_valid():
			NavigationServer3D.map_force_update(bound_map)
	if actor.has_method("set_tactical_context"):
		actor.set_tactical_context(_tactical_queries, _attack_tokens, _vantage_points)
	actor.setup(player, _cover_points, _firing_board)
	player.boons.register_enemy(actor)
	enemies.append(actor)
	actor.health.died.connect(_on_enemy_died.bind(actor))

func _on_enemy_died(_source: Node, _actor: Enemy) -> void:
	# Health emits synchronously; finish after all death cleanup has run.
	if is_instance_valid(_actor):
		_last_enemy_kill_pos = _actor.global_position
		_has_last_enemy_kill_pos = true
	enemy_defeated.emit(self,_actor)
	if _actor == boss:
		boss_drop_position = _actor.global_position
	_check_clear.call_deferred()

func living_enemies() -> int:
	var count := 0
	for actor in enemies:
		if is_instance_valid(actor) and not actor.health.is_dead():
			count += 1
	return count

func awaiting_deep_kiln() -> bool:
	return _kiln_wave_pending() \
		and (not _kiln_route.furnace_terraces or living_enemies() == 0)


func _kiln_wave_pending() -> bool:
	return is_instance_valid(_kiln_route) and has_pending_waves()


func awaiting_yard_advance() -> bool:
	return is_instance_valid(_yard_route) and has_pending_waves() and living_enemies() == 0


func awaiting_court_advance() -> bool:
	return is_instance_valid(_court_route) and has_pending_waves() and living_enemies() == 0


func awaiting_crossing_advance() -> bool:
	return is_instance_valid(_crossing_route) and has_pending_waves() and living_enemies() == 0


func _crossed_wave_threshold() -> bool:
	if is_instance_valid(_crossing_route) and has_pending_waves():
		return _crossing_route.to_local(player.global_position).z < FearRealm.CHOIR_LINES[_waves_spawned - 1]
	if is_instance_valid(_court_route) and has_pending_waves():
		return _court_route.to_local(player.global_position).z < _court_route.court_wave_threshold(_waves_spawned)
	if _kiln_wave_pending():
		return _kiln_route.to_local(player.global_position).z < _kiln_route.kiln_wave_threshold(_waves_spawned)
	if is_instance_valid(_yard_route) and has_pending_waves():
		return _yard_route.to_local(player.global_position).z < SlothRealm.YARD_LINES[_waves_spawned - 1]
	return false


func _physics_process(delta: float) -> void:
	if fallen or transitioning:
		set_physics_process(false)
		return
	_tactical_queries.step_physics_frame(Engine.get_physics_frames())
	_attack_tokens.prune()
	if _nav_rebake_cooldown > 0.0:
		_nav_rebake_cooldown = maxf(0.0, _nav_rebake_cooldown - delta)
	if _nav_rebake_dirty and _nav_rebake_cooldown <= 0.0 and is_instance_valid(_region):
		var targets: Array[NavigationRegion3D] = _dirty_nav_regions if not _dirty_nav_regions.is_empty() else _nav_regions
		var any_baking := false
		for reg in targets:
			if is_instance_valid(reg) and reg.is_baking():
				any_baking = true
				break
		if not any_baking:
			_nav_rebake_dirty = false
			var to_bake: Array[NavigationRegion3D] = []
			for reg in targets:
				if is_instance_valid(reg):
					to_bake.append(reg)
			_dirty_nav_regions.clear()
			_nav_rebake_cooldown = NAV_REBAKE_COOLDOWN
			for reg in to_bake:
				reg.bake_navigation_mesh(true)
			if is_instance_valid(_boss_region) and not _boss_region.is_baking():
				_boss_region.bake_navigation_mesh(true)
	if _rift_portal_ground_pending and is_instance_valid(rift_portal):
		var nav_ready := not is_instance_valid(_region) \
			or NavigationServer3D.map_get_iteration_id(_region.get_navigation_map()) > 0
		if not nav_ready and _rift_portal_ground_wait_frames < 2:
			_rift_portal_ground_wait_frames += 1
		else:
			_rift_portal_ground_pending = false
			var resolved := _resolve_floor_rift_portal_placement()
			rift_portal.position = resolved["position"]
			rift_portal_spawn_info = resolved
	if shop_room:
		_update_shop_pedestals()
	if is_instance_valid(rift_portal) and is_instance_valid(player):
		_sync_rift_portal_state()
	if is_instance_valid(player) and (is_instance_valid(keepsake_box) or exit_ready):
		_sync_interact_focus()
	if _crossed_wave_threshold():
		_spawn_wave(_waves_spawned)
		if not has_pending_waves() and not shop_room and not exit_ready and not is_instance_valid(rift_portal) and not is_instance_valid(keepsake_box) \
				and not _nav_rebake_dirty and _nav_rebake_cooldown <= 0.0 \
				and not _tactical_queries.has_pending() \
				and (floor_timer == null or not floor_timer.enabled):
			set_physics_process(false)


func _on_player_damaged(amount: float, _body_part: Hitbox.BodyPart, _source: Node) -> void:
	if amount <= 0.0 or cleared or fallen:
		return
	if is_instance_valid(player) and player.health != null:
		if player.health.last_damage_context.get("tag", &"") == &"rift_cost":
			return
	_room_player_damaged = true


func was_player_damaged_in_room() -> bool:
	return _room_player_damaged


func refresh_keepsake_runtime() -> void:
	if is_instance_valid(rift_portal):
		rift_portal.set_free_entry(keepsake_free_rift)
		_sync_rift_portal_state()
	if is_instance_valid(keepsake_box):
		var rank := MetaProgression.keepsake_rank(active_keepsake_id)
		keepsake_box.setup(active_keepsake_id, rank, boss_keepsake_swap_available)


func _should_use_entry_orb() -> bool:
	return campaign and depth == 0 and room_index == 0 \
		and not skip_entry_reward and not boss_room \
		and not rest_room and not shop_room and not rift_room


func _check_clear() -> void:
	if cleared or fallen or awaiting_entry_boon:
		return
	if boss_room:
		if not is_instance_valid(boss) or boss.health.is_dead():
			_finish_boss_defeat()
		return
	if has_pending_waves():
		if not is_instance_valid(_kiln_route) and not is_instance_valid(_yard_route) and not is_instance_valid(_court_route) \
				and not is_instance_valid(_crossing_route) and living_enemies() <= 2:
			_spawn_wave(_waves_spawned)
		return
	if living_enemies() > 0:
		return
	cleared = true
	_sync_rift_portal_state()
	var is_combat_room := not rest_room and not shop_room and not rift_room
	if is_combat_room and is_instance_valid(player) and player.boons != null:
		player.boons.apply_mirror_room_clear_mend("%d:%d:%d" % [depth, realm, room_index])
	if is_combat_room:
		_trigger_combat_room_clear()
	else:
		stage_cleared.emit(self)
		_spawn_talent_orb()


static func clear_profile(tier: ClearTier) -> Dictionary:
	return CLEAR_PROFILES.get(tier, CLEAR_PROFILES[ClearTier.COMBAT])


func _trigger_combat_room_clear() -> void:
	var effective_reward := room_reward if room_reward >= 0 else realm
	var accent := DoorRewardMarker.color_for(effective_reward)
	var kill_pos := _last_enemy_kill_pos
	if not _has_last_enemy_kill_pos and is_instance_valid(player):
		var fwd := -player.global_basis.z
		fwd.y = 0.0
		kill_pos = player.global_position + (fwd.normalized() if fwd.length_squared() > 0.01 else Vector3(0.0, 0.0, -1.0)) * 4.0

	var tier := ClearTier.MINIBOSS if is_miniboss else ClearTier.COMBAT
	var profile := clear_profile(tier)
	var allow_hitstop := RunState.fixture == null and not get_tree().paused \
		and is_instance_valid(player) and not player.health.is_dead()
	var hitstop_started := false
	if allow_hitstop:
		hitstop_started = HitStop.request_priority(
			get_tree(),
			profile["hold_duration"],
			profile["hold_scale"],
			profile["priority"],
			_on_clear_hitstop_finished,
			profile["release_duration"],
			profile["release_start_scale"],
			profile["slowmo_duration"],
			profile["slowmo_start_scale"],
			profile["slowmo_end_scale"]
		)

	if is_instance_valid(player) and not player.health.is_dead():
		var reduce_cam := player.reduced_motion
		var shake_deg := float(profile["shake_degrees"]) * (0.25 if reduce_cam else 1.0)
		var fov_p := float(profile["fov_punch"]) * (0.20 if reduce_cam else 1.0)
		player.add_view_shake(
			shake_deg,
			fov_p,
			float(profile["shake_duration"]),
			true,
			float(profile["camera_duration"])
		)
	CrystalBurst.spawn(self, kill_pos + Vector3.UP * 0.9, realm, &"shatter")

	var payload := {
		"kill_position": kill_pos,
		"accent": accent,
		"realm": realm,
		"room_reward": effective_reward,
		"is_miniboss": is_miniboss,
		"clear_tier": tier,
		"hitstop_active": hitstop_started,
		"hitstop_hold_duration": profile["hold_duration"] if hitstop_started else 0.0,
		"hitstop_slowmo_duration": profile["slowmo_duration"] if hitstop_started else 0.0,
		"hitstop_release_duration": profile["release_duration"] if hitstop_started else 0.0,
		"hitstop_duration": profile["total_duration"] if hitstop_started else 0.0,
		"pulse_duration": profile["pulse_duration"],
		"pulse_hold_ratio": profile["pulse_hold_ratio"],
		"pulse_slowmo_ratio": profile["pulse_slowmo_ratio"],
		"pulse_peak": profile["pulse_peak"],
		"muffle_cutoff_hz": profile["muffle_cutoff_hz"],
	}
	if hitstop_started:
		orb_spawn_state = OrbSpawnState.IMPACT_HOLD
	combat_room_cleared.emit(self, payload)
	stage_cleared.emit(self)
	if not hitstop_started:
		_spawn_talent_orb()


func _on_clear_hitstop_finished() -> void:
	if orb_spawn_state != OrbSpawnState.IMPACT_HOLD or fallen or not is_inside_tree():
		return
	_spawn_talent_orb()


func _finish_boss_defeat() -> void:
	if boss_defeated:
		return
	boss_defeated = true
	_clear_boss_escorts()
	if not deprivations.has(realm):
		deprivations.append(realm)
	player.fragments.configure_deprivation(deprivations)
	_sync_warnings()
	geometry.call("set_deprivation", true)
	for actor in enemies:
		_apply_actor_deprivation(actor)
	_refresh_enemy_tempo()

	var profile := clear_profile(ClearTier.BOSS)
	var allow_hitstop := RunState.fixture == null and not get_tree().paused \
		and is_instance_valid(player) and not player.health.is_dead()
	var boss_hitstop_started := false
	if allow_hitstop:
		boss_hitstop_started = HitStop.request_priority(
			get_tree(),
			profile["hold_duration"],
			profile["hold_scale"],
			profile["priority"],
			_on_boss_clear_hitstop_finished,
			profile["release_duration"],
			profile["release_start_scale"],
			profile["slowmo_duration"],
			profile["slowmo_start_scale"],
			profile["slowmo_end_scale"]
		)
	if is_instance_valid(player) and not player.health.is_dead():
		var reduce_cam := player.reduced_motion
		var shake_deg := float(profile["shake_degrees"]) * (0.25 if reduce_cam else 1.0)
		var fov_p := float(profile["fov_punch"]) * (0.20 if reduce_cam else 1.0)
		player.add_view_shake(
			shake_deg,
			fov_p,
			float(profile["shake_duration"]),
			true,
			float(profile["camera_duration"])
		)
	if is_inside_tree():
		CrystalBurst.spawn(self, boss_drop_position + Vector3.UP * 1.4, realm, &"shatter")
	_boss_impact_holding = boss_hitstop_started
	realm_defeated.emit(self)
	if not boss_hitstop_started:
		_spawn_boss_shard()


func _spawn_boss_shard() -> void:
	if is_instance_valid(shard) or cleared or fallen:
		return
	# Revisited debug maps can already own the shard; do not create an uncollectable gate.
	if player.fragments.has_shard(realm):
		_on_shard_collected(realm)
		return
	shard = SHARD.instantiate() as PsycheShardPickup
	shard.realm = realm
	var desired := boss_drop_position + Vector3(2, 0, 2)
	var landing := NavigationServer3D.map_get_closest_point(_region.get_navigation_map(), desired)
	shard.position = landing + Vector3.UP * 0.1
	shard.setup(player)
	shard.collected.connect(_on_shard_collected)
	add_child(shard)


func _on_boss_clear_hitstop_finished() -> void:
	if not _boss_impact_holding or fallen or not is_inside_tree():
		return
	_boss_impact_holding = false
	_spawn_boss_shard()

func _on_shard_collected(value: int) -> void:
	if value != realm or cleared or fallen:
		return
	cleared = true
	if boss_room and boss_direct_bonus:
		# 「直闯首领」补偿在击败首领并拾取碎片后发放：升级完才解开首领房出口门扉。
		boss_direct_bonus = false
		_offer_resonance_reward("%s · 直闯首领 · 额外心智共振（Lv+1）" % TITLES[realm], 1, "boss_direct_bonus")
	else:
		_reward_context = "shard"
		_finish_reward()
	stage_cleared.emit(self)

func offer_entry_reward() -> void:
	if not cleared and not fallen and not is_instance_valid(selection):
		_offer_reward(true)


## Where the orb rises in stage-local space: dynamically resolved in front of the
## player on verified walkable ground, avoiding walls, pillars, boundaries and abyss
## edges with deterministic radial + navigation fallbacks.
func _orb_spawn_position() -> Dictionary:
	var nav_map: RID = _region.get_navigation_map() if is_instance_valid(_region) else RID()
	var anchor := gate.position if is_instance_valid(gate) else Vector3.ZERO
	return OrbSpawnResolver.resolve(self, player, nav_map, anchor)


## Places the opening room's initial boon orb safely in front of the player.
## Waits one physics frame so Jolt static colliders, previous-stage teardown,
## player grounding and navigation sync have flushed before resolving ground height.
## No enemies are active yet; claiming this orb opens the opening 3-core picker,
## and confirming a choice spawns the first room's combat encounter.
func _spawn_entry_talent_orb() -> void:
	if not awaiting_entry_boon or fallen or cleared or is_instance_valid(talent_orb):
		return
	if is_inside_tree():
		await get_tree().physics_frame
	if not is_inside_tree() or not awaiting_entry_boon or fallen or cleared or is_instance_valid(talent_orb):
		return
	_spawn_talent_orb(OrbRole.ENTRY)


## The talent orb rises and crystallizes in front of the player (either as the
## opening starter-boon orb before combat, or after the room-clear hitstop).
## It is deliberately NOT a paused UI: the player walks up and presses interact,
## which opens the reward offer.
func _spawn_talent_orb(role: OrbRole = OrbRole.CLEAR) -> void:
	if is_instance_valid(talent_orb) or fallen:
		return
	_orb_ready = true
	orb_role = role
	orb_spawn_state = OrbSpawnState.MATERIALIZING
	if is_instance_valid(_prepared_orb):
		talent_orb = _prepared_orb
		_prepared_orb = null
	else:
		talent_orb = TalentOrb.new()
	talent_orb.name = "TalentOrb"
	talent_orb.set_player(player)
	var spawn := _orb_spawn_position()
	last_orb_spawn_info = spawn.duplicate(true)
	last_orb_spawn_info["role"] = &"entry" if role == OrbRole.ENTRY else &"clear"
	var spot: Vector3 = spawn["position"]
	talent_orb.set_ground_height(spawn["ground_y"])
	talent_orb.position = Vector3(spot.x, talent_orb.hover_height(), spot.z)
	if is_instance_valid(player):
		var face := player.global_position - spot
		face.y = 0.0
		if face.length_squared() > 0.0001:
			talent_orb.rotation.y = atan2(-face.x, -face.z)
	talent_orb.set_idle_enabled(false)
	add_child(talent_orb)
	# Shatter the obsidian shell into its faceted plates, then rise & reassemble in front of the player.
	talent_orb.set_core_visible(false)
	talent_orb.scatter(1.35, ORB_ARRIVAL_PIECE_STEP, 0.72)
	var effective_reward := realm if role == OrbRole.ENTRY else (room_reward if room_reward >= 0 else realm)
	var accent := DoorRewardMarker.color_for(effective_reward)
	talent_orb.set_accent(accent)
	if role == OrbRole.CLEAR and room_reward >= 4:
		reward_marker = DOOR_MARKER.instantiate() as DoorRewardMarker
		reward_marker.reward = room_reward as DoorRewardMarker.Reward
		reward_marker.hint = _orb_marker_hint(room_reward)
		talent_orb.add_child(reward_marker)
		reward_marker.position = Vector3(0.0, 1.45, 0.0)
		# TalentOrb turns its -Z aperture toward the player, while DoorRewardMarker faces +Z.
		reward_marker.rotation.y = PI
	orb_materializing.emit(self, talent_orb, last_orb_spawn_info)
	_play_orb_arrival(accent, float(spawn["ground_y"]))


## Restrained Matte Obsidian Crystal arrival ritual: an engraved octagonal floor
## shock-sigil opens beneath the spawn point, an 8-sided refractive crystal prism
## and dark crystal splinters draw upward while the obsidian geode rises and locks
## together, and the cut-crystal core ignites at the moment of closure.
func _play_orb_arrival(accent: Color, ground_y: float) -> void:
	_clear_arrival_vfx()
	var orb := talent_orb
	if not is_instance_valid(orb):
		return
	var floor_origin := Vector3(orb.position.x, ground_y, orb.position.z)
	var rim := accent.lerp(Color(0.96, 0.94, 0.90), 0.45)

	_arrival_vfx_root = Node3D.new()
	_arrival_vfx_root.name = "OrbArrivalVFX"
	_arrival_vfx_root.position = floor_origin
	add_child(_arrival_vfx_root)

	# 1. Engraved octagonal crystal floor shock-sigil (pinned cleanly to floor).
	if _orb_sigil_mesh == null:
		_orb_sigil_mesh = QuadMesh.new()
		_orb_sigil_mesh.size = Vector2(3.6, 3.6)
	var sigil := MeshInstance3D.new()
	sigil.name = "ArrivalSigil"
	sigil.mesh = _orb_sigil_mesh
	sigil.position = Vector3(0.0, 0.036, 0.0)
	sigil.rotation.x = -PI * 0.5
	sigil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sigil_mat := ShaderMaterial.new()
	sigil_mat.shader = ORB_SPAWN_PRISM_SHADER
	sigil_mat.set_shader_parameter("mode", 0)
	sigil_mat.set_shader_parameter("accent_color", accent)
	sigil_mat.set_shader_parameter("rim_color", rim)
	sigil_mat.set_shader_parameter("progress", 0.0)
	sigil_mat.set_shader_parameter("opacity", 0.95)
	sigil.material_override = sigil_mat
	_arrival_vfx_root.add_child(sigil)

	# 2. Faceted 8-sided crystal refraction prism veil (collapses inward into core).
	if _orb_prism_mesh == null:
		_orb_prism_mesh = CylinderMesh.new()
		_orb_prism_mesh.top_radius = 0.54
		_orb_prism_mesh.bottom_radius = 0.86
		_orb_prism_mesh.height = 2.45
		_orb_prism_mesh.radial_segments = 8
		_orb_prism_mesh.rings = 1
		_orb_prism_mesh.cap_top = false
		_orb_prism_mesh.cap_bottom = false
	var prism := MeshInstance3D.new()
	prism.name = "ArrivalPrism"
	prism.mesh = _orb_prism_mesh
	prism.position = Vector3(0.0, 1.24, 0.0)
	prism.scale = Vector3(1.12, 0.35, 1.12)
	prism.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var prism_mat := ShaderMaterial.new()
	prism_mat.shader = ORB_SPAWN_PRISM_SHADER
	prism_mat.set_shader_parameter("mode", 1)
	prism_mat.set_shader_parameter("accent_color", accent)
	prism_mat.set_shader_parameter("rim_color", rim)
	prism_mat.set_shader_parameter("progress", 0.0)
	prism_mat.set_shader_parameter("opacity", 0.92)
	prism.material_override = prism_mat
	_arrival_vfx_root.add_child(prism)

	# 3. Eight deterministic dark-crystal splinters spiraling upward into the geode.
	var splinter_pivot := Node3D.new()
	splinter_pivot.name = "ArrivalSplinters"
	_arrival_vfx_root.add_child(splinter_pivot)
	var splinter_mat := StandardMaterial3D.new()
	splinter_mat.albedo_color = Color(0.06, 0.07, 0.09, 1.0).lerp(accent, 0.22)
	splinter_mat.metallic = 0.35
	splinter_mat.roughness = 0.18
	splinter_mat.emission_enabled = true
	splinter_mat.emission = accent
	splinter_mat.emission_energy_multiplier = 0.75
	var splinters: Array[MeshInstance3D] = []
	for i in 8:
		var shard := MeshInstance3D.new()
		shard.mesh = PsycheShardMesh.splinter_mesh()
		shard.material_override = splinter_mat
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ang := float(i) * TalentOrb.GOLDEN
		var radius := 1.08 + 0.14 * float(i % 3)
		shard.position = Vector3(cos(ang) * radius, 0.08 + float(i % 4) * 0.11, sin(ang) * radius)
		shard.rotation = Vector3(0.35 * float(i % 3), ang, 0.28 * float((i + 1) % 3))
		shard.scale = Vector3.ONE * (0.85 + 0.25 * float(i % 2))
		splinter_pivot.add_child(shard)
		splinters.append(shard)

	# 4. Restrained realm-tinted crystallization light (fades into orb AuraLight).
	var burst := OmniLight3D.new()
	burst.name = "ArrivalLight"
	burst.position = Vector3(0.0, orb.base_height, 0.0)
	burst.light_color = accent.lerp(Color.WHITE, 0.20)
	burst.light_energy = 0.0
	burst.omni_range = 6.2
	burst.omni_attenuation = 1.6
	burst.shadow_enabled = false
	_arrival_vfx_root.add_child(burst)

	# Drive the geode rise + staggered facet convergence.
	orb.start_rise(ORB_ARRIVAL_RISE_DROP, ORB_ARRIVAL_RISE_TIME)
	orb.reveal_pieces(ORB_ARRIVAL_REVEAL)
	orb.assemble(ORB_ARRIVAL_ASSEMBLE_TIME, ORB_ARRIVAL_ASSEMBLE_DELAY)

	var lock_time := maxf(
		ORB_ARRIVAL_RISE_TIME * 0.96,
		orb.assembly_seconds(ORB_ARRIVAL_ASSEMBLE_TIME, ORB_ARRIVAL_ASSEMBLE_DELAY) - 0.30
	)
	var vfx_root := _arrival_vfx_root
	var hover_y := orb.base_height
	_arrival_tween = create_tween()
	_arrival_tween.set_parallel(true)
	_arrival_tween.tween_method(
		func(p: float) -> void:
			if not is_instance_valid(vfx_root):
				return
			sigil_mat.set_shader_parameter("progress", p)
			prism_mat.set_shader_parameter("progress", p)
			if is_instance_valid(prism):
				prism.rotation.y = p * 1.15
				var rad_scale := lerpf(1.12, 0.42, p * p)
				var h_scale := lerpf(0.35, 1.05, sin(minf(p * 1.35, 1.0) * PI * 0.5))
				prism.scale = Vector3(rad_scale, h_scale, rad_scale)
			if is_instance_valid(splinter_pivot):
				splinter_pivot.rotation.y = p * 2.6
			var eased := 1.0 - pow(1.0 - p, 2.4)
			for idx in splinters.size():
				var s := splinters[idx]
				if not is_instance_valid(s):
					continue
				var ang := float(idx) * TalentOrb.GOLDEN
				var r0 := 1.08 + 0.14 * float(idx % 3)
				var r_now := lerpf(r0, 0.18, eased)
				var y_now := lerpf(0.08 + float(idx % 4) * 0.11, hover_y, eased)
				s.position = Vector3(cos(ang) * r_now, y_now, sin(ang) * r_now)
				s.scale = Vector3.ONE * lerpf(0.95, 0.04, smoothstep(0.55, 1.0, p))
	, 0.0, 1.0, lock_time + 0.38)
	_arrival_tween.tween_property(burst, "light_energy", 2.4, 0.24) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_arrival_tween.tween_property(burst, "light_energy", 0.0, lock_time + 0.24).set_delay(0.24) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_arrival_tween.chain().tween_callback(func() -> void:
		if is_instance_valid(vfx_root):
			vfx_root.queue_free()
		if _arrival_vfx_root == vfx_root:
			_arrival_vfx_root = null
	)

	_arrival_core_tween = create_tween()
	_arrival_core_tween.tween_interval(lock_time)
	_arrival_core_tween.tween_callback(func() -> void:
		if is_instance_valid(orb) and orb == talent_orb:
			orb.fade_core_in(0.42)
			orb.set_idle_enabled(true)
			if orb_spawn_state == OrbSpawnState.MATERIALIZING:
				orb_spawn_state = OrbSpawnState.READY
	)


func _clear_arrival_vfx() -> void:
	if _arrival_tween != null:
		_arrival_tween.kill()
		_arrival_tween = null
	if _arrival_core_tween != null:
		_arrival_core_tween.kill()
		_arrival_core_tween = null
	if is_instance_valid(_arrival_vfx_root):
		_arrival_vfx_root.queue_free()
	_arrival_vfx_root = null


## True while the orb is on the ground waiting to be claimed; the HUD uses it to
## decide whether the prompt should point at the orb or at the door.
func orb_pending() -> bool:
	return _orb_ready and is_instance_valid(talent_orb)


## True while the altar can still be used: the HUD reads it for the prompt.
func rest_altar_pending() -> bool:
	return rest_room and not rest_used and not fallen \
		and geometry != null and geometry.has_method("rest_position")


## Shared reach + WORLD line-of-sight guard so HUD prompt and interaction agree.
func can_interact_rest() -> bool:
	if not rest_altar_pending() or transitioning or get_tree().paused:
		return false
	if not is_instance_valid(player):
		return false
	var altar: Vector3 = geometry.to_global(geometry.call("rest_position"))
	if player.global_position.distance_to(altar) > REST_INTERACT_RANGE:
		return false
	var ray := PhysicsRayQueryParameters3D.create(player.eye_position(),altar+Vector3.UP,CollisionLayers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Effective HP recovered by the sanctuary's 50% max-HP heal (matches Health.heal()).
func rest_heal_amount() -> float:
	if not is_instance_valid(player) or player.health == null or player.health.is_dead():
		return 0.0
	var raw_cap := ceilf(player.health.max_health * REST_HEAL_FRACTION)
	var effective := raw_cap * clampf(player.health.healing_multiplier, 0.0, 10.0)
	var missing := maxf(0.0, player.health.max_health - player.health.health)
	return minf(effective, missing)


## Single-use 50% max-HP heal at the sanctuary altar (Hades fountain parity).
func request_rest() -> bool:
	if not can_interact_rest():
		return false
	var raw_cap := ceilf(player.health.max_health * REST_HEAL_FRACTION)
	var healed := player.health.heal(raw_cap)
	rest_used = true
	if geometry.has_method("set_rest_consumed"):
		geometry.call("set_rest_consumed",true)
	if geometry.has_method("play_rest_pulse"):
		geometry.call("play_rest_pulse")
	rest_healed.emit(self,healed)
	return true


func _build_shop_pedestals() -> void:
	for existing in shop_pedestals:
		if is_instance_valid(existing):
			existing.queue_free()
	shop_pedestals.clear()
	var anchor: Vector3 = geometry.call("rest_position") if geometry != null and geometry.has_method("rest_position") else Vector3(0.0, 0.0, -2.0)
	if geometry != null:
		anchor = geometry.to_global(anchor)
	var manager := player.boons if is_instance_valid(player) else null
	var build_opts := shop_offer_options.duplicate(true)
	if shop_reroll_count > 0:
		build_opts["reroll_count"] = shop_reroll_count
	build_opts["price_multiplier"] = float(edict_snapshot.get("shop_price_multiplier", 1.0))
	var offers := ShopPedestal.build_shop_offers(run_seed, depth, realm, room_index, manager, build_opts)
	for i in mini(offers.size(), SHOP_PEDESTAL_OFFSETS.size()):
		var pedestal := ShopPedestal.new()
		pedestal.name = "ShopPedestal%d" % i
		pedestal.configure(offers[i])
		pedestal.position = anchor + SHOP_PEDESTAL_OFFSETS[i]
		add_child(pedestal)
		if shop_purchased_slots.has(i):
			pedestal.mark_sold_out()
		shop_pedestals.append(pedestal)
	_update_shop_pedestals()


func _update_shop_pedestals() -> void:
	if not shop_room or not is_instance_valid(player):
		return
	var focused := nearest_shop_pedestal()
	var dust := RunDirector.mind_dust
	for pedestal in shop_pedestals:
		if is_instance_valid(pedestal):
			pedestal.update_proximity(player.global_position, dust, pedestal == focused)


func all_shop_sold_out() -> bool:
	if shop_pedestals.is_empty():
		return false
	for pedestal in shop_pedestals:
		if is_instance_valid(pedestal) and not pedestal.sold_out:
			return false
	return true


func can_reroll_shop() -> bool:
	if not shop_room or fallen or transitioning or get_tree().paused:
		return false
	if is_instance_valid(selection) or is_instance_valid(resonance_selection) or is_instance_valid(hammer_selection) or is_instance_valid(rift_selection):
		return false
	return rerolls_remaining > 0 and not all_shop_sold_out() and not shop_pedestals.is_empty()


func request_shop_reroll() -> bool:
	if not can_reroll_shop():
		return false
	rerolls_remaining -= 1
	shop_reroll_count += 1
	var manager := player.boons if is_instance_valid(player) else null
	var build_opts := shop_offer_options.duplicate(true)
	build_opts["reroll_count"] = shop_reroll_count
	build_opts["price_multiplier"] = float(edict_snapshot.get("shop_price_multiplier", 1.0))
	var fresh_offers := ShopPedestal.build_shop_offers(run_seed, depth, realm, room_index, manager, build_opts)
	for i in mini(shop_pedestals.size(), fresh_offers.size()):
		var pedestal := shop_pedestals[i]
		if not is_instance_valid(pedestal) or pedestal.sold_out or shop_purchased_slots.has(i):
			continue
		pedestal.configure(fresh_offers[i])
	_update_shop_pedestals()
	if is_instance_valid(player) and player.boons != null:
		player.boons.feedback(player.global_position + Vector3.UP * 1.4, Color("e5b756"), 0.85)
	reroll_spent.emit(self)
	shop_rerolled.emit(self, shop_reroll_count)
	return true


func nearest_shop_pedestal(include_sold_out := false) -> ShopPedestal:
	if not shop_room or not is_instance_valid(player) or shop_pedestals.is_empty():
		return null
	var best: ShopPedestal = null
	var best_dist := INF
	var space := get_world_3d().direct_space_state
	for pedestal in shop_pedestals:
		if not is_instance_valid(pedestal):
			continue
		if pedestal.sold_out and not include_sold_out:
			continue
		var dist := player.global_position.distance_to(pedestal.global_position)
		if dist > ShopPedestal.INTERACT_RANGE or dist >= best_dist:
			continue
		var ray := PhysicsRayQueryParameters3D.create(
			player.eye_position(),
			pedestal.global_position + Vector3.UP * 1.6,
			CollisionLayers.WORLD
		)
		if pedestal.body_rid.is_valid():
			ray.exclude = [pedestal.body_rid]
		if not space.intersect_ray(ray).is_empty():
			continue
		best_dist = dist
		best = pedestal
	return best


func can_interact_shop() -> bool:
	if not shop_room or fallen or transitioning or get_tree().paused:
		return false
	if is_instance_valid(selection) or is_instance_valid(resonance_selection) or is_instance_valid(hammer_selection):
		return false
	return nearest_shop_pedestal() != null


func request_shop_purchase() -> bool:
	if not can_interact_shop():
		return false
	var target := nearest_shop_pedestal()
	if target == null:
		return false
	return purchase_shop_pedestal(target.slot_index)


func purchase_shop_pedestal(slot_index: int) -> bool:
	if not shop_room or fallen or transitioning or get_tree().paused:
		return false
	if is_instance_valid(selection) or is_instance_valid(resonance_selection) or is_instance_valid(hammer_selection):
		return false
	if slot_index < 0 or slot_index >= shop_pedestals.size():
		return false
	var pedestal := shop_pedestals[slot_index]
	if not is_instance_valid(pedestal) or pedestal.sold_out:
		return false
	if not RunDirector.spend_mind_dust(pedestal.price):
		pedestal.play_denied_feedback()
		shop_purchase_failed.emit(self, slot_index, pedestal.title, pedestal.price, RunDirector.mind_dust)
		return false
	pedestal.play_purchase_pulse()
	pedestal.mark_sold_out()
	if not shop_purchased_slots.has(slot_index):
		shop_purchased_slots.append(slot_index)
	_fulfill_shop_item(pedestal)
	_update_shop_pedestals()
	return true


func _fulfill_shop_item(pedestal: ShopPedestal) -> void:
	var payload: Dictionary = {
		"title": pedestal.title,
		"summary": pedestal.summary,
		"item_kind": pedestal.item_kind,
		"boon_realm": pedestal.boon_realm,
		"slot_index": pedestal.slot_index,
	}
	match pedestal.item_kind:
		ShopPedestal.ItemKind.BOON:
			var target_sin := pedestal.boon_realm if pedestal.boon_realm >= 0 else -1
			payload["deferred_picker"] = true
			shop_item_purchased.emit(self, pedestal.slot_index, pedestal.item_kind, pedestal.price, payload)
			_offer_reward(false, target_sin, "皇冠补给站 · %s" % pedestal.title, "shop_boon")
		ShopPedestal.ItemKind.PRIDE_EDICT:
			var pride_sin := ShopPedestal.pride_sin_value()
			var pride_ready := pride_sin >= 0 and not ShopPedestal.available_pride_cards(player.boons).is_empty()
			payload["pride_fallback"] = not pride_ready
			payload["deferred_picker"] = true
			shop_item_purchased.emit(self, pedestal.slot_index, pedestal.item_kind, pedestal.price, payload)
			if pride_ready:
				_offer_reward(false, pride_sin, "皇冠补给站 · %s" % pedestal.title, "shop_pride")
			else:
				_offer_reward(false, -1, "皇冠补给站 · 心魔祝福", "shop_boon")
		ShopPedestal.ItemKind.HAMMER:
			payload["deferred_picker"] = true
			shop_item_purchased.emit(self, pedestal.slot_index, pedestal.item_kind, pedestal.price, payload)
			special_reward_requested.emit(self, int(DoorRewardMarker.Reward.HAMMER), {
				"realm": realm,
				"depth": depth,
				"room_index": room_index,
				"shop_room": true,
				"slot_index": pedestal.slot_index,
			})
			if special_reward_handler.is_valid():
				special_reward_handler.call(self, int(DoorRewardMarker.Reward.HAMMER))
			else:
				_offer_hammer_reward("皇冠补给站 · 重铸锤", "shop_hammer")
		ShopPedestal.ItemKind.RESONANCE:
			payload["deferred_picker"] = true
			shop_item_purchased.emit(self, pedestal.slot_index, pedestal.item_kind, pedestal.price, payload)
			_offer_resonance_reward("皇冠补给站 · 强化果实", 1, "shop_resonance")
		ShopPedestal.ItemKind.VITALITY:
			_vitality_bonus += ShopPedestal.VITALITY_MAX_HP_ADD
			var before_hp := player.health.health
			player.stats.set_modifier(&"room_vitality_bonus", {Stats.MAX_HEALTH: {"add": _vitality_bonus}})
			var healed := maxf(0.0, player.health.health - before_hp)
			payload["max_health_add"] = ShopPedestal.VITALITY_MAX_HP_ADD
			payload["healed"] = healed
			shop_item_purchased.emit(self, pedestal.slot_index, pedestal.item_kind, pedestal.price, payload)
		ShopPedestal.ItemKind.HEAL:
			var heal_cap := roundf(player.health.max_health * ShopPedestal.HEAL_FRACTION)
			var healed := player.health.heal(heal_cap)
			payload["healed"] = healed
			shop_item_purchased.emit(self, pedestal.slot_index, pedestal.item_kind, pedestal.price, payload)
		ShopPedestal.ItemKind.REROLL:
			rerolls_remaining = mini(rerolls_remaining + 1, 10)
			payload["reroll_add"] = 1
			payload["rerolls_remaining"] = rerolls_remaining
			shop_item_purchased.emit(self, pedestal.slot_index, pedestal.item_kind, pedestal.price, payload)
		_:
			shop_item_purchased.emit(self, pedestal.slot_index, pedestal.item_kind, pedestal.price, payload)


func edict_offer_count() -> int:
	return clampi(int(edict_snapshot.get("offer_count", 3)), 2, 3)


func _edict_elite_quota_multiplier() -> int:
	return maxi(1, int(edict_snapshot.get("elite_quota_multiplier", 1)))


func _roll_elite_affix() -> StringName:
	if not bool(edict_snapshot.get("elite_affixes_enabled", false)):
		return &""
	var pool := EdictCatalog.ELITE_AFFIXES
	if pool.is_empty():
		return &""
	return pool[_offer_rng.randi_range(0, pool.size() - 1)]


func get_extreme_measures_rank() -> int:
	if extreme_measures_rank > 0:
		return clampi(extreme_measures_rank, 0, EdictCatalog.max_rank("h7"))
	return clampi(int(edict_snapshot.get("extreme_measures_rank", 0)), 0, EdictCatalog.max_rank("h7"))


func get_floor_timer_remaining() -> float:
	if floor_timer != null and floor_timer.enabled:
		return floor_timer.remaining_seconds
	return floor_timer_remaining


func is_floor_timer_paused_room() -> bool:
	return shop_room or rest_room or rift_room or cleared or boss_defeated or awaiting_entry_boon \
		or is_instance_valid(revive_sequence)


func _setup_edict_runtime() -> void:
	if edict_snapshot.is_empty():
		return
	extreme_measures_rank = maxi(extreme_measures_rank, int(edict_snapshot.get("extreme_measures_rank", 0)))
	if is_instance_valid(player) and player.health != null:
		player.health.healing_multiplier = clampf(float(edict_snapshot.get("healing_multiplier", 1.0)), 0.0, 10.0)
	var limit_sec := float(edict_snapshot.get("floor_time_limit_sec", 0.0))
	var dps := float(edict_snapshot.get("overtime_dps", EdictCatalog.OVERTIME_DPS))
	floor_timer = EdictFloorTimer.new()
	floor_timer.configure(limit_sec, floor_timer_remaining, dps)
	floor_timer.set_paused(is_floor_timer_paused_room(), SimClock.now())
	var total_h := int(edict_snapshot.get("total_heat", 0))
	if total_h > 0 or floor_timer.enabled:
		edict_overlay = EdictRunOverlay.new()
		edict_overlay.name = "EdictRunOverlay"
		add_child(edict_overlay)
		edict_overlay.update_state(total_h, floor_timer, get_extreme_measures_rank())
	if floor_timer.enabled:
		if not is_instance_valid(_edict_timer_driver):
			_edict_timer_driver = EdictTimerDriver.new()
			_edict_timer_driver.name = "EdictTimerDriver"
			_edict_timer_driver.host = self
			add_child(_edict_timer_driver)


func _step_edict_floor_timer() -> void:
	if floor_timer == null or not floor_timer.enabled:
		return
	var now_sec := SimClock.now()
	var should_pause := fallen or transitioning or is_floor_timer_paused_room() or get_tree().paused \
		or is_instance_valid(selection) or is_instance_valid(resonance_selection) \
		or is_instance_valid(hammer_selection) or is_instance_valid(rift_selection) \
		or is_instance_valid(keepsake_selection)
	if should_pause:
		floor_timer.set_paused(true, now_sec)
	else:
		if floor_timer.paused:
			floor_timer.set_paused(false, now_sec)
		var dmg := floor_timer.step_sim_clock(now_sec)
		if dmg > 0.0 and is_instance_valid(player) and player.health != null and not player.health.is_dead():
			player.health.apply_true_damage(dmg, null, &"edict_overtime")
	if is_instance_valid(edict_overlay):
		edict_overlay.update_state(int(edict_snapshot.get("total_heat", 0)), floor_timer, get_extreme_measures_rank())


func notify_bounty_claimed(claim: Dictionary) -> void:
	if not bool(claim.get("claimed", false)):
		return
	if not is_instance_valid(edict_overlay):
		edict_overlay = EdictRunOverlay.new()
		edict_overlay.name = "EdictRunOverlay"
		add_child(edict_overlay)
		edict_overlay.update_state(int(edict_snapshot.get("total_heat", 0)), floor_timer, get_extreme_measures_rank())
	edict_overlay.show_bounty_claimed(claim)


## Read-only HUD captions. Floor room count is latched on floor entry so killing
## Sloth inside its own boss room never rewrites the current floor from 6 to 5.
func has_rest_room_in_floor() -> bool:
	return _floor_has_rest

func total_floor_rooms() -> int:
	return 6 if has_rest_room_in_floor() else 5

func display_room_number() -> int:
	if boss_room:
		return total_floor_rooms()
	if rest_room:
		return 5
	return clampi(room_index + 1, 1, total_floor_rooms())

func room_badge_text() -> String:
	if rift_room:
		return "潜意识裂隙 · 过渡室"
	if rest_room:
		return "休息室 5/6"
	if boss_room:
		return "首领 %d/%d" % [total_floor_rooms(),total_floor_rooms()]
	if shop_room:
		return "补给站 %d/%d" % [display_room_number(),total_floor_rooms()]
	if is_miniboss:
		return "精英试炼 %d/%d" % [display_room_number(),total_floor_rooms()]
	return "房间 %d/%d" % [display_room_number(),total_floor_rooms()]


## Called when the player presses interact next to the orb: swallow the orb, then
## fulfill the exact reward promised by the door that led into this room.
func claim_talent() -> void:
	if not _orb_ready or not is_instance_valid(talent_orb):
		return
	var claimed_role := orb_role
	_orb_ready = false
	orb_role = OrbRole.NONE
	orb_spawn_state = OrbSpawnState.CLAIMED
	_clear_arrival_vfx()
	var orb := talent_orb
	talent_orb = null
	if is_instance_valid(reward_marker):
		reward_marker.queue_free()
	reward_marker = null
	orb.set_collision_enabled(false)
	orb.set_idle_enabled(false)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(orb, "scale", Vector3.ONE * 0.02, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(orb, "position", orb.position + Vector3.UP * 1.6, 0.3) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(orb.queue_free)
	if claimed_role == OrbRole.ENTRY:
		offer_entry_reward()
	else:
		_fulfill_room_reward()


func _fulfill_room_reward() -> void:
	match room_reward:
		DoorRewardMarker.Reward.RESONANCE:
			var delta := 2 if is_miniboss else 1
			var res_title := ("%s · 精英试炼双倍共振（Lv+2）" % TITLES[realm]) if is_miniboss else ("%s · 心智共振" % TITLES[realm])
			_offer_resonance_reward(res_title, delta, "resonance")
		DoorRewardMarker.Reward.VITALITY:
			_reward_context = "vitality"
			_vitality_bonus += VITALITY_REWARD_HEALTH
			var before_hp := player.health.health
			player.stats.set_modifier(&"room_vitality_bonus", {Stats.MAX_HEALTH: {"add": _vitality_bonus}})
			var healed := maxf(0.0, player.health.health - before_hp)
			room_reward_granted.emit(self, int(DoorRewardMarker.Reward.VITALITY), {
				"max_health_add": VITALITY_REWARD_HEALTH,
				"healed": healed,
			})
			_finish_reward()
		DoorRewardMarker.Reward.MIND_DUST:
			_reward_context = "mind_dust"
			room_reward_granted.emit(self, int(DoorRewardMarker.Reward.MIND_DUST), {
				"mind_dust": DUST_DOOR_REWARD,
			})
			_finish_reward()
		DoorRewardMarker.Reward.PRIDE:
			special_reward_requested.emit(self, int(DoorRewardMarker.Reward.PRIDE), {
				"realm": realm,
				"depth": depth,
				"room_index": room_index,
			})
			if special_reward_handler.is_valid():
				special_reward_handler.call(self, int(DoorRewardMarker.Reward.PRIDE))
			else:
				room_reward_granted.emit(self, int(DoorRewardMarker.Reward.PRIDE), {
					"placeholder": true,
					"fallback": "boon_offer",
				})
				var min_rar := BoonData.Rarity.RARE if is_miniboss else BoonData.Rarity.COMMON
				var epic_mult := 2 if is_miniboss else 1
				_offer_reward(false, -1, "%s · 皇冠律令（占位赐福）" % TITLES[realm], "clear", min_rar, epic_mult)
		DoorRewardMarker.Reward.RIFT, DoorRewardMarker.Reward.HAMMER, DoorRewardMarker.Reward.SHOP:
			special_reward_requested.emit(self, room_reward, {
				"realm": realm,
				"depth": depth,
				"room_index": room_index,
			})
			if special_reward_handler.is_valid():
				special_reward_handler.call(self, room_reward)
			else:
				_reward_context = "special_fallback"
				room_reward_granted.emit(self, room_reward, {
					"placeholder": true,
					"fallback": "mind_dust",
					"mind_dust": DUST_DOOR_REWARD,
				})
				_finish_reward()
		DoorRewardMarker.Reward.SLOTH, DoorRewardMarker.Reward.FEAR, DoorRewardMarker.Reward.WRATH, DoorRewardMarker.Reward.SORROW:
			if is_miniboss:
				_offer_reward(false, room_reward,
					"%s · 精英试炼 · %s（稀有+）" % [TITLES[realm], DoorRewardMarker.title_for(room_reward)],
					"clear", BoonData.Rarity.RARE, 2)
			else:
				_offer_reward(false, room_reward)
		_:
			if is_miniboss:
				_offer_reward(false, -1, "%s · 精英试炼奖励（稀有+）" % TITLES[realm], "clear", BoonData.Rarity.RARE, 2)
			else:
				_offer_reward(false, -1)


func trigger_resonance_reward() -> void:
	if fallen or is_instance_valid(selection) or is_instance_valid(resonance_selection):
		return
	var delta := 2 if is_miniboss else 1
	var res_title := ("%s · 精英试炼双倍共振（Lv+2）" % TITLES[realm]) if is_miniboss else ("%s · 心智共振" % TITLES[realm])
	_offer_resonance_reward(res_title, delta, "resonance")


## 「首领侧门」：从竞技场侧翼（+X 一侧）入场并面向首领；找不到可站地面则退回正门出生点。
func _apply_boss_side_entry() -> void:
	if not is_inside_tree():
		return
	await get_tree().physics_frame
	if not is_inside_tree() or not is_instance_valid(player) or fallen or boss_defeated:
		return
	var base_local := to_local(player.position - Vector3.UP * 0.1)
	if geometry != null and geometry.has_method("player_spawn"):
		base_local = to_local(geometry.to_global(geometry.call("player_spawn") as Vector3))
	var candidates: Array[Vector3] = []
	for dx: float in [5.5, 4.5, 6.5, 3.5, 7.5, 2.5]:
		candidates.append(Vector3(base_local.x + dx, base_local.y, base_local.z))
		candidates.append(Vector3(base_local.x + dx, base_local.y, base_local.z + 1.4))
		candidates.append(Vector3(base_local.x + dx, base_local.y, base_local.z - 1.4))
	var spot := _probe_walkable_floor(candidates, base_local, 0.55, 0.55, 0.45)
	if spot.distance_to(base_local) > 0.05:
		player.position = spot + Vector3.UP * 0.1
	var look := to_global(Vector3(0.0, spot.y + 1.2, -8.0))
	if player.has_method("aim_at"):
		player.call("aim_at", look)
	else:
		var to := look - player.global_position
		player.rotation.y = atan2(-to.x, -to.z)


func _offer_resonance_reward(custom_title := "", upgrade_delta := 1, context := "resonance") -> void:
	_reward_context = context
	pending_resonance_delta = maxi(upgrade_delta, 1)
	var offers := BoonOffers.pick_resonance(player.boons, _offer_rng, edict_offer_count())
	_resonance_offer = offers.duplicate()
	if offers.is_empty():
		if campaign:
			var dust_amt := RESONANCE_FALLBACK_DUST * pending_resonance_delta
			var dust_msg := "无可强化赐福 · 转为保底奖励 +%d 思绪尘" % dust_amt
			resonance_fallback_granted.emit(self, &"mind_dust", dust_amt, dust_msg)
		else:
			var hp_amt := RESONANCE_FALLBACK_HEALTH * float(pending_resonance_delta)
			_fallback_vitality_bonus += hp_amt
			player.stats.set_modifier(&"resonance_fallback_vitality", {Stats.MAX_HEALTH: {"add": _fallback_vitality_bonus}})
			var hp_msg := "无可强化赐福 · 转为保底奖励 +%d 最大生命" % int(hp_amt)
			resonance_fallback_granted.emit(self, &"max_health", int(hp_amt), hp_msg)
		_finish_reward()
		return
	var picker_title := custom_title if not custom_title.is_empty() else ("%s · 心智共振" % TITLES[realm])
	resonance_requested.emit(self, offers, picker_title)


func attach_resonance_picker(picker: RewardPicker) -> void:
	if picker == null:
		return
	selection = picker
	resonance_selection = picker
	if picker.has_signal("upgraded"):
		picker.connect("upgraded", _resonance_chosen)
	if picker.has_signal("reroll_requested"):
		picker.connect("reroll_requested", _reroll_resonance)
	if picker.has_signal("skipped"):
		picker.connect("skipped", _reward_skipped)


func _reroll_resonance() -> void:
	if rerolls_remaining <= 0 or not is_instance_valid(resonance_selection) or not is_instance_valid(player):
		return
	rerolls_remaining -= 1
	var next_offer := BoonOffers.pick_resonance(player.boons, _offer_rng, edict_offer_count(), _resonance_offer)
	if not next_offer.is_empty():
		_resonance_offer = next_offer
	if resonance_selection.has_method("update_offer"):
		resonance_selection.call("update_offer", _resonance_offer, rerolls_remaining)
	if resonance_selection.has_method("show_reroll_cost"):
		resonance_selection.call("show_reroll_cost")
	reroll_spent.emit(self)


func _resonance_chosen(card: BoonData, from_lv: int, to_lv: int) -> void:
	resonance_upgraded.emit(self, card, from_lv, to_lv)
	_finish_reward()


func trigger_hammer_reward(custom_title := "", context := "hammer") -> void:
	if fallen or is_instance_valid(selection) or is_instance_valid(resonance_selection) or is_instance_valid(hammer_selection):
		return
	_offer_hammer_reward(custom_title, context)


func _offer_hammer_reward(custom_title := "", context := "hammer") -> void:
	_reward_context = context
	if not is_instance_valid(player):
		_grant_hammer_fallback(context, "无可重铸武器 · 保底发放 +%d 思绪尘" % WeaponHammerCatalog.FALLBACK_DUST_AMOUNT)
		return
	var weapon_id := player.equipped_weapon_id
	var equipped := player.get_active_hammers()
	var offers := WeaponHammerCatalog.pick_offers(_offer_rng, weapon_id, equipped, edict_offer_count())
	if offers.is_empty():
		var msg := "认知重铸锤已满（%d/%d） · 保底发放 +%d 思绪尘" % [
			equipped.size(),
			WeaponHammerCatalog.MAX_HAMMERS_PER_RUN,
			WeaponHammerCatalog.FALLBACK_DUST_AMOUNT,
		]
		_grant_hammer_fallback(context, msg)
		return
	var picker_title := custom_title if not custom_title.is_empty() else ("%s · 认知重铸锤" % TITLES[realm])
	hammer_requested.emit(self, offers, weapon_id, equipped, picker_title)


func _grant_hammer_fallback(context: String, message: String) -> void:
	_reward_context = context
	var amount := WeaponHammerCatalog.FALLBACK_DUST_AMOUNT
	hammer_fallback_granted.emit(self, amount, message)
	room_reward_granted.emit(self, int(DoorRewardMarker.Reward.HAMMER), {
		"fallback": "hammer_exhausted",
		"mind_dust": amount,
	})
	_finish_reward()


func attach_hammer_picker(picker: RewardPicker) -> void:
	if picker == null:
		return
	selection = picker
	hammer_selection = picker
	if picker.has_signal("hammer_chosen"):
		picker.connect("hammer_chosen", _hammer_chosen)
	if picker.has_signal("skipped"):
		picker.connect("skipped", _reward_skipped)


func _hammer_chosen(spec: WeaponHammerCatalog.HammerSpec) -> void:
	if spec != null and is_instance_valid(player):
		var next_ids := player.get_active_hammers()
		if WeaponHammerCatalog.can_equip(player.equipped_weapon_id, next_ids, spec.id):
			next_ids.append(spec.id)
			player.set_active_hammers(next_ids)
		hammer_selected.emit(self, spec.id)
	_finish_reward()

func _offer_reward(entry := false, sin_filter: int = -1, custom_title := "", context := "", min_rarity: int = BoonData.Rarity.COMMON, epic_weight_mult: int = 1) -> void:
	_reward_context = context if not context.is_empty() else ("enter" if entry else "clear")
	# 初始天赋球的颜色就是本领域（realm），它和清场天赋球一样带着确定的心魔：
	# 三选一与后续重抽都只能出这一系的核心卡。
	_reward_sin_filter = int(realm) if entry else sin_filter
	_reward_min_rarity = BoonData.Rarity.COMMON if entry else min_rarity
	_reward_epic_weight_mult = 1 if entry else maxi(epic_weight_mult, 1)
	var extra_rare_epic := _keepsake_bonus_for_filter(_reward_sin_filter)
	var offer_n := edict_offer_count()
	_reward_offer = BoonOffers.pick(player.boons,_offer_rng,offer_n,_reward_sin_filter,[],entry,_reward_min_rarity,_reward_epic_weight_mult,extra_rare_epic)
	# 不再在没牌时退回 -1 全池混合发牌：球色已经锁定心魔，宁可空池显示"当前没有可选赐福"。
	if _reward_offer.is_empty() and _reward_min_rarity > BoonData.Rarity.COMMON:
		# Preserve the miniboss RARE+ contract: when no eligible RARE+ boon exists
		# yet for the player's current build, convert cleanly into Miniboss Double
		# Resonance (Lv+2, or doubled 0-card fallback) instead of leaking COMMON cards.
		var fallback_title := "%s · 精英试炼 · 无稀有池转为双倍共振（Lv+2）" % TITLES[realm]
		_offer_resonance_reward(fallback_title, 2, "resonance")
		return
	_build_picker(custom_title)


## 领域机制说明从选卡前的一次性面板，改成了卡片自己的悬浮提示（见
## BoonPresentation.realm_help_inline）。面板类仍保留给截图与独立诊断，但正式
## 流程不再弹出，也就不再需要"这个领域已经介绍过"的存档状态。
func _prepare_room_rewards() -> void:
	if _orb_sigil_mesh == null:
		_orb_sigil_mesh = QuadMesh.new()
		_orb_sigil_mesh.size = Vector2(3.6, 3.6)
	if _orb_prism_mesh == null:
		_orb_prism_mesh = CylinderMesh.new()
		_orb_prism_mesh.top_radius = 0.54
		_orb_prism_mesh.bottom_radius = 0.86
		_orb_prism_mesh.height = 2.45
		_orb_prism_mesh.radial_segments = 8
		_orb_prism_mesh.rings = 1
		_orb_prism_mesh.cap_top = false
		_orb_prism_mesh.cap_bottom = false
	if not is_instance_valid(_prepared_orb):
		_prepared_orb = TalentOrb.new()
		_prepared_orb.prepare()
	if not is_instance_valid(_prepared_picker):
		_prepared_picker = PICKER.instantiate() as BoonPicker
		_prepared_picker.prebuild_ui()
	if not has_meta("reward_shader_warmed"):
		set_meta("reward_shader_warmed", true)
		var warmup := RewardShaderWarmup.new()
		warmup.name = "RewardShaderWarmup"
		var sigil := MeshInstance3D.new()
		sigil.mesh = _orb_sigil_mesh
		sigil.scale = Vector3.ONE * 0.001
		sigil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sigil.extra_cull_margin = 16384.0
		var sigil_mat := ShaderMaterial.new()
		sigil_mat.shader = ORB_SPAWN_PRISM_SHADER
		sigil_mat.set_shader_parameter("mode", 0)
		sigil_mat.set_shader_parameter("opacity", 0.0)
		sigil.material_override = sigil_mat
		warmup.add_child(sigil)
		var prism := MeshInstance3D.new()
		prism.mesh = _orb_prism_mesh
		prism.scale = Vector3.ONE * 0.001
		prism.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prism.extra_cull_margin = 16384.0
		var prism_mat := ShaderMaterial.new()
		prism_mat.shader = ORB_SPAWN_PRISM_SHADER
		prism_mat.set_shader_parameter("mode", 1)
		prism_mat.set_shader_parameter("opacity", 0.0)
		prism.material_override = prism_mat
		warmup.add_child(prism)
		if not _prepared_orb._shell_meshes.is_empty():
			var orb_mi := MeshInstance3D.new()
			orb_mi.mesh = _prepared_orb._shell_meshes[0].mesh
			orb_mi.scale = Vector3.ONE * 0.001
			orb_mi.transparency = 0.99
			orb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			orb_mi.extra_cull_margin = 16384.0
			# the shell is a ShaderMaterial now: warm the scatter-heat path, which
			# is the branch that first appears when the orb shatters into pieces
			var warm_shell := ShaderMaterial.new()
			warm_shell.shader = TalentOrb.SHELL_SHADER
			warm_shell.set_shader_parameter("scatter_glow", 1.0)
			warm_shell.set_shader_parameter("seam_glow", 1.0)
			orb_mi.material_override = warm_shell
			warmup.add_child(orb_mi)
		if not _prepared_orb._core_meshes.is_empty():
			var core_mi := MeshInstance3D.new()
			core_mi.mesh = _prepared_orb._core_meshes[0].mesh
			core_mi.scale = Vector3.ONE * 0.001
			core_mi.transparency = 0.99
			core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			core_mi.extra_cull_margin = 16384.0
			core_mi.material_override = _prepared_orb._core_material
			warmup.add_child(core_mi)
		var halo_quad := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(TalentOrb.HALO_SIZE, TalentOrb.HALO_SIZE)
		halo_quad.mesh = quad
		halo_quad.rotation.x = -PI * 0.5
		halo_quad.scale = Vector3.ONE * 0.001
		halo_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo_quad.extra_cull_margin = 16384.0
		var warm_halo := ShaderMaterial.new()
		warm_halo.shader = TalentOrb.HALO_SHADER
		halo_quad.material_override = warm_halo
		warmup.add_child(halo_quad)
		add_child(warmup)


func _exit_tree() -> void:
	var restore_hitstop := false
	if orb_spawn_state == OrbSpawnState.IMPACT_HOLD:
		orb_spawn_state = OrbSpawnState.NONE
		restore_hitstop = true
	if _boss_impact_holding:
		_boss_impact_holding = false
		restore_hitstop = true
	if restore_hitstop:
		HitStop.restore()
	_clear_arrival_vfx()
	if is_instance_valid(_prepared_orb) and not _prepared_orb.is_inside_tree():
		_prepared_orb.queue_free()
	_prepared_orb = null
	if is_instance_valid(_prepared_picker) and not _prepared_picker.is_inside_tree():
		_prepared_picker.queue_free()
	_prepared_picker = null
	_tactical_queries.clear()
	_attack_tokens.clear()
	_cleanup_standard_nav_links()
	_cleanup_boss_nav_map()


func get_tactical_query_queue() -> TacticalQuery3D:
	return _tactical_queries


func get_attack_token_pool() -> AttackTokenPool:
	return _attack_tokens


func _wake_for_tactical_query() -> void:
	if fallen or transitioning:
		return
	set_physics_process(true)


func _collect_tactical_points() -> void:
	_cover_points.clear()
	_vantage_points.clear()
	for node in find_children("*", "", true, false):
		if node is CoverPoint:
			_cover_points.append(node as CoverPoint)
		elif node is Node3D and node.is_in_group("vantage_point"):
			_vantage_points.append(node as Node3D)


func _build_picker(custom_title := "") -> void:
	if is_instance_valid(_prepared_picker):
		selection = _prepared_picker
		_prepared_picker = null
	else:
		selection = PICKER.instantiate() as BoonPicker
	add_child(selection)
	var entry := _reward_context == "enter"
	var picker_title := custom_title
	if picker_title.is_empty():
		if entry:
			picker_title = "选择初始馈赠"
		elif _reward_sin_filter >= 0 and _reward_sin_filter < 4:
			picker_title = "%s · %s" % [TITLES[realm], DoorRewardMarker.title_for(_reward_sin_filter)]
		else:
			picker_title = "%s · 门扉馈赠" % TITLES[realm]
	selection.setup(_reward_offer,player.boons,picker_title,rerolls_remaining)
	selection.reroll_requested.connect(_reroll_reward)
	selection.chosen.connect(_reward_chosen)
	selection.skipped.connect(_reward_skipped)
	if selection.has_signal("renounced"):
		selection.renounced.connect(_reward_renounced)

func _reroll_reward() -> void:
	if rerolls_remaining <= 0 or not is_instance_valid(selection):
		return
	rerolls_remaining -= 1
	var entry := _reward_context == "enter"
	var extra_rare_epic := _keepsake_bonus_for_filter(_reward_sin_filter)
	var offer_n := edict_offer_count()
	var next_offer := BoonOffers.pick(player.boons,_offer_rng,offer_n,_reward_sin_filter,_reward_offer,entry,_reward_min_rarity,_reward_epic_weight_mult,extra_rare_epic)
	# 重抽同样只在当前心魔内进行：不退回 -1 全池，抽不出新卡就保留原三张。
	if not next_offer.is_empty():
		_reward_offer = next_offer
	selection.update_offer(_reward_offer,rerolls_remaining)
	selection.show_reroll_cost()
	reroll_spent.emit(self)

func _reward_chosen(card: BoonData) -> void:
	Events.boon_chosen.emit(card)
	reward_selected.emit(self,card)
	_finish_reward()

func _reward_skipped() -> void:
	_finish_reward()

func _reward_renounced(reward: Dictionary) -> void:
	var hp_add := float(reward.get("max_health_add", 0))
	var dust_add := int(reward.get("mind_dust", 0))
	if not campaign and hp_add > 0.0 and is_instance_valid(player):
		_renunciation_hp_bonus += hp_add
		player.stats.set_modifier(&"mirror_renunciation_hp", {Stats.MAX_HEALTH: {"add": _renunciation_hp_bonus}})
	if is_instance_valid(player) and player.boons != null:
		player.boons.feedback(player.global_position + Vector3.UP * 1.2, Color("b686f5"), 0.9)
	room_reward_granted.emit(self, -1, {
		"max_health_add": hp_add,
		"mind_dust": dust_add,
		"source": "renunciation",
	})
	boon_renounced.emit(self, reward.duplicate(true))
	_finish_reward()

func _finish_reward() -> void:
	selection = null
	resonance_selection = null
	hammer_selection = null
	pending_resonance_delta = 1
	var completed := _reward_context
	_reward_context = ""
	if completed == "enter":
		if not boss_room and not is_instance_valid(_prepared_picker):
			_prepared_picker = PICKER.instantiate() as BoonPicker
			_prepared_picker.prebuild_ui()
		if not boss_room and not is_instance_valid(_prepared_orb):
			_prepared_orb = TalentOrb.new()
			_prepared_orb.prepare()
		if awaiting_entry_boon:
			awaiting_entry_boon = false
			orb_spawn_state = OrbSpawnState.NONE
			if floor_timer != null and floor_timer.enabled:
				floor_timer.set_paused(is_floor_timer_paused_room(), SimClock.now())
			_spawn_encounter()
			for actor in enemies:
				_apply_actor_deprivation(actor)
			_refresh_enemy_tempo()
			entry_combat_started.emit(self)
		return
	if completed.begins_with("shop_"):
		shop_transaction_settled.emit(self)
		return
	if completed == "boss_direct_bonus":
		# 击败首领后的额外升级：升级完才解开首领房出口门扉。
		if cleared:
			_unlock_gate()
		return
	_unlock_gate()

func _door_x_offsets(count: int) -> Array[float]:
	match count:
		2:
			return TWO_DOOR_OFFSETS
		3:
			return THREE_DOOR_OFFSETS
		_:
			return [0.0]


func _clear_dynamic_doors() -> void:
	for entry in exit_door_entries:
		var node: Node = entry.get("node")
		if is_instance_valid(node) and node != _sealed_gate:
			node.queue_free()
		var marker: Node = entry.get("marker")
		if is_instance_valid(marker) and node == _sealed_gate:
			marker.queue_free()
	exit_door_entries.clear()
	exit_door_nodes.clear()


func _effective_exit_doors(label_text := "") -> Array[Dictionary]:
	if not exit_door_options.is_empty():
		var copy: Array[Dictionary] = []
		for opt in exit_door_options:
			copy.append(opt.duplicate(true))
		return copy
	if shop_room:
		var alt_sin := (realm + 1) % 4
		return [
			{
				"index": 0,
				"room_index": room_index + 1,
				"room_type": "combat",
				"reward_type": realm,
				"is_miniboss": false,
				"label": DoorRewardMarker.title_for(realm),
			},
			{
				"index": 1,
				"room_index": room_index + 1,
				"room_type": "combat",
				"reward_type": alt_sin,
				"is_miniboss": false,
				"label": DoorRewardMarker.title_for(alt_sin),
			},
		]
	var default_label := label_text if not label_text.is_empty() else ("首领门扉" if rest_room else "下一关")
	var default_type := "boss" if rest_room else ("next_floor" if boss_room else "combat")
	return [{
		"index": 0,
		"room_index": room_index + 1,
		"room_type": default_type,
		"reward_type": -1,
		"is_miniboss": false,
		"label": default_label,
	}]


func _door_accent_color(door_data: Dictionary) -> Color:
	var reward_val := int(door_data.get("reward_type", -1))
	if reward_val >= 0:
		return DoorRewardMarker.color_for(reward_val)
	if str(door_data.get("room_type", "")) == "boss":
		return Color("e69a5c")
	return Color("cbb37a")


func _door_display_title(door_data: Dictionary) -> String:
	var custom := str(door_data.get("label", ""))
	var reward_val := int(door_data.get("reward_type", -1))
	var miniboss_flag := bool(door_data.get("is_miniboss", false))
	if reward_val >= 0:
		var title := DoorRewardMarker.title_for(reward_val)
		return "【中Boss】" + title if miniboss_flag else title
	if not custom.is_empty():
		return custom.split("\n")[0]
	return "首领门扉" if rest_room else "下一关门扉"


func _portal_realm_id() -> String:
	return REALMS[clampi(realm, 0, REALMS.size() - 1)]


func _build_door_arch(node_name: String, origin: Vector3, door_data: Dictionary) -> Dictionary:
	var portal := ObsidianAstrolabePortal.new()
	portal.name = node_name
	portal.position = origin
	var accent := _door_accent_color(door_data)
	var idx := int(door_data.get("index", 0))
	portal.configure(
		ObsidianAstrolabePortal.Preset.COMBAT_DOOR,
		_portal_realm_id(),
		accent,
		ObsidianAstrolabePortal.PortalState.UNLOCKED,
		float(idx) * 1.15
	)
	add_child(portal)

	var marker: DoorRewardMarker = null
	var reward_val := int(door_data.get("reward_type", -1))
	if reward_val >= 0:
		marker = DOOR_MARKER.instantiate() as DoorRewardMarker
		marker.name = "RewardMarker"
		marker.show_medallion = true
		marker.compact_title = true
		marker.reward = reward_val as DoorRewardMarker.Reward
		marker.badge = "【中Boss · 精英试炼】" if bool(door_data.get("is_miniboss", false)) else ""
		marker.hint = ""
		marker.position = portal.crown_marker_position()
		portal.add_child(marker)

	var label := Label3D.new()
	label.name = "DoorPrompt"
	label.position = portal.status_label_position()
	label.font_size = 34
	label.pixel_size = 0.0046
	label.outline_size = 11
	label.outline_modulate = Color(0.03, 0.04, 0.06, 0.98)
	label.double_sided = true
	label.modulate = accent.lerp(Color(0.96, 0.94, 0.88), 0.50)
	var key := KeyHint.of("interact")
	var base_label := ""
	if reward_val >= 0:
		# Keep interact prompt hidden in 3D when DoorRewardMarker + HUD proximity bar are active;
		# retain semantic text for accessibility/tests without cluttering the portal aperture.
		label.text = "按 %s 进入" % key
		label.visible = false
	else:
		var custom_text := str(door_data.get("label", "下一关"))
		base_label = custom_text
		label.text = custom_text if custom_text.contains("进入") else "%s · 按 %s 进入" % [custom_text, key]
		label.visible = true
	portal.add_child(label)

	return {
		"index": idx,
		"data": door_data.duplicate(true),
		"node": portal,
		"portal": portal,
		"label": label,
		"marker": marker,
		"base_label": base_label,
		"label_accent": accent,
		"locked": false,
		"selected": false,
	}


## Unlocks 1, 2, or 3 mutually exclusive exit doors on the exit platform.
func _unlock_gate(label_text := "") -> void:
	exit_ready = true
	chosen_door.clear()
	chosen_door_index = -1
	_clear_dynamic_doors()
	var doors := _effective_exit_doors(label_text)
	if doors.size() == 1:
		var door_data := doors[0]
		_sealed_gate.visible = true
		_sealed_gate.position = _exit_anchor
		gate = _sealed_gate
		_gate_label = _sealed_gate_label
		var accent := _door_accent_color(door_data)
		if is_instance_valid(_sealed_portal):
			_sealed_portal.set_accent(accent)
			_sealed_portal.set_state(ObsidianAstrolabePortal.PortalState.UNLOCKED)
		var reward_val := int(door_data.get("reward_type", -1))
		var marker: DoorRewardMarker = null
		var single_base_label := ""
		if reward_val >= 0:
			marker = DOOR_MARKER.instantiate() as DoorRewardMarker
			marker.name = "RewardMarker"
			marker.show_medallion = true
			marker.compact_title = true
			marker.reward = reward_val as DoorRewardMarker.Reward
			marker.badge = "【中Boss · 精英试炼】" if bool(door_data.get("is_miniboss", false)) else ""
			marker.hint = ""
			marker.position = _sealed_portal.crown_marker_position() if is_instance_valid(_sealed_portal) else Vector3(0.0, 5.14, 0.20)
			_sealed_gate.add_child(marker)
			_gate_label.text = "按 %s 进入" % KeyHint.of("interact")
			_gate_label.visible = false
		else:
			var custom_label := label_text if not label_text.is_empty() else str(door_data.get("label", ""))
			var first_line := custom_label.split("\n")[0]
			var key := KeyHint.of("interact")
			if first_line.is_empty():
				single_base_label = "下一关"
				_gate_label.text = "下一关 · 按 %s 进入" % key
			elif first_line.contains("进入"):
				single_base_label = first_line
				_gate_label.text = first_line
			else:
				single_base_label = first_line
				_gate_label.text = "%s · 按 %s 进入" % [first_line, key]
			_gate_label.modulate = accent.lerp(Color(0.96, 0.94, 0.88), 0.50)
			_gate_label.visible = true
		exit_door_entries.append({
			"index": 0,
			"data": door_data.duplicate(true),
			"node": _sealed_gate,
			"portal": _sealed_portal,
			"label": _gate_label,
			"marker": marker,
			"base_label": single_base_label,
			"label_accent": accent,
			"locked": false,
			"selected": false,
		})
		exit_door_nodes.append(_sealed_gate)
	else:
		_sealed_gate.visible = false
		var offsets := _door_x_offsets(doors.size())
		for i in doors.size():
			var pos := Vector3(_exit_anchor.x + offsets[i], _exit_anchor.y, _exit_anchor.z)
			var entry := _build_door_arch("ExitDoor_%d" % i, pos, doors[i])
			exit_door_entries.append(entry)
			exit_door_nodes.append(entry["node"])
		gate = exit_door_nodes[0]
		_gate_label = exit_door_entries[0]["label"]
	if boss_room and cleared:
		_spawn_boss_keepsake_box()
	set_physics_process(true)
	_sync_interact_focus()
	exit_doors_unlocked.emit(self, doors)


func _keepsake_bonus_for_filter(sin_filter: int) -> float:
	if sin_filter < 0 or sin_filter > 3:
		return 0.0
	return maxf(0.0, float(keepsake_sin_rare_bonus.get(sin_filter, keepsake_sin_rare_bonus.get(str(sin_filter), 0.0))))


func _spawn_boss_keepsake_box() -> void:
	if is_instance_valid(keepsake_box):
		refresh_keepsake_runtime()
		return
	var anchor := _exit_anchor
	var candidates: Array[Vector3] = [
		Vector3(anchor.x + 3.2, anchor.y, anchor.z + 2.4),
		Vector3(anchor.x - 3.2, anchor.y, anchor.z + 2.4),
		Vector3(anchor.x + 2.4, anchor.y, anchor.z + 3.6),
		Vector3(anchor.x, anchor.y, anchor.z + 3.2),
	]
	var pos := _probe_walkable_floor(candidates, Vector3(anchor.x + 3.0, anchor.y, anchor.z + 2.4))
	keepsake_box = KeepsakeBox.new()
	keepsake_box.name = "PortableKeepsakeBox"
	keepsake_box.position = pos
	# Turn slightly toward the central exit lane so the open obsidian chest faces the player.
	keepsake_box.rotation.y = -0.45 if pos.x >= anchor.x else 0.45
	var ks_id := active_keepsake_id if KeepsakeCatalog.is_valid(active_keepsake_id) else MetaProgression.equipped_keepsake
	keepsake_box.setup(ks_id, MetaProgression.keepsake_rank(ks_id), boss_keepsake_swap_available)
	add_child(keepsake_box)
	set_physics_process(true)


func can_interact_keepsake_box() -> bool:
	if not is_instance_valid(keepsake_box) or fallen or transitioning or get_tree().paused:
		return false
	if is_instance_valid(selection) or is_instance_valid(resonance_selection) or is_instance_valid(hammer_selection) or is_instance_valid(rift_selection) or is_instance_valid(keepsake_selection):
		return false
	return keepsake_box.is_in_range(player)


func request_keepsake_box_interact() -> bool:
	if not can_interact_keepsake_box():
		return false
	open_boss_keepsake_box()
	return true


func open_boss_keepsake_box() -> Node:
	if is_instance_valid(keepsake_selection):
		return keepsake_selection
	if is_instance_valid(keepsake_box):
		keepsake_box.set_prompt_visible(false)
	keepsake_box_open_requested.emit(self)
	return keepsake_selection


func attach_keepsake_picker(ui: Node) -> void:
	if not is_instance_valid(ui):
		return
	keepsake_selection = ui
	if ui.has_signal("closed") and not ui.is_connected("closed", _on_keepsake_picker_closed):
		ui.connect("closed", _on_keepsake_picker_closed, CONNECT_ONE_SHOT)


func _on_keepsake_picker_closed() -> void:
	keepsake_selection = null
	refresh_keepsake_runtime()
	_sync_interact_focus()


func _commit_boss_keepsake_swap(new_id: String) -> bool:
	if not boss_keepsake_swap_available or not KeepsakeCatalog.is_valid(new_id) or not MetaProgression.is_keepsake_unlocked(new_id):
		return false
	if new_id == active_keepsake_id:
		return false
	if campaign:
		keepsake_swap_requested.emit(self, new_id)
		var swapped := (active_keepsake_id == new_id and not boss_keepsake_swap_available)
		if swapped:
			refresh_keepsake_runtime()
		return swapped
	if not MetaProgression.equip_keepsake(new_id, true):
		return false
	active_keepsake_id = new_id
	boss_keepsake_swap_available = false
	keepsake_free_rift = KeepsakeCatalog.grants_free_rift_entry(new_id)
	keepsake_rift_rarity_bonus = KeepsakeCatalog.rift_rarity_bonus(new_id, MetaProgression.keepsake_rank(new_id))
	refresh_keepsake_runtime()
	return true


func get_exit_door_position(door_index: int) -> Vector3:
	if door_index >= 0 and door_index < exit_door_nodes.size() and is_instance_valid(exit_door_nodes[door_index]):
		return exit_door_nodes[door_index].global_position
	return gate.global_position if is_instance_valid(gate) else _exit_anchor


func is_door_locked(door_index: int) -> bool:
	if door_index < 0 or door_index >= exit_door_entries.size():
		return true
	return bool(exit_door_entries[door_index].get("locked", false))


func nearest_exit_door_info() -> Dictionary:
	if not is_instance_valid(player) or exit_door_entries.is_empty():
		return {
			"index": -1,
			"position": gate.global_position if is_instance_valid(gate) else _exit_anchor,
			"title": "首领门扉" if rest_room else "下一关门扉",
			"focused": false,
		}
	var focus := get_focused_interact()
	var focus_door_idx := int(focus.get("index", -1)) if int(focus.get("kind", InteractFocus.Kind.NONE)) == InteractFocus.Kind.EXIT_DOOR else -1
	if focus_door_idx >= 0 and focus_door_idx < exit_door_entries.size():
		var focused_entry := exit_door_entries[focus_door_idx]
		var focused_node: Node3D = focused_entry.get("node")
		if is_instance_valid(focused_node) and not bool(focused_entry.get("locked", false)):
			return {
				"index": focus_door_idx,
				"position": focused_node.global_position,
				"title": _door_display_title(focused_entry.get("data", {})),
				"distance": player.global_position.distance_to(focused_node.global_position),
				"focused": true,
			}
	var best_idx := -1
	var best_dist := INF
	for i in exit_door_entries.size():
		var entry := exit_door_entries[i]
		if bool(entry.get("locked", false)):
			continue
		var node: Node3D = entry.get("node")
		if not is_instance_valid(node):
			continue
		var dist := player.global_position.distance_to(node.global_position)
		if dist < best_dist:
			best_dist = dist
			best_idx = i
	if best_idx < 0:
		best_idx = 0
	var chosen_entry := exit_door_entries[best_idx]
	var chosen_node: Node3D = chosen_entry.get("node")
	return {
		"index": best_idx,
		"position": chosen_node.global_position if is_instance_valid(chosen_node) else _exit_anchor,
		"title": _door_display_title(chosen_entry.get("data", {})),
		"distance": best_dist,
		"focused": false,
	}


func _exit_door_focus_candidates() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not exit_ready or not is_instance_valid(player) or exit_door_entries.is_empty():
		return out
	var world := get_world_3d()
	var space := world.direct_space_state if world != null else null
	var exclude_rids: Array[RID] = []
	if is_instance_valid(keepsake_box):
		var box_rid := keepsake_box.collider_rid()
		if box_rid.is_valid():
			exclude_rids.append(box_rid)
	for i in exit_door_entries.size():
		var entry := exit_door_entries[i]
		if bool(entry.get("locked", false)):
			continue
		var node: Node3D = entry.get("node")
		if not is_instance_valid(node):
			continue
		var dist := player.global_position.distance_to(node.global_position)
		if dist > EXIT_INTERACT_RANGE:
			continue
		if space != null:
			var ray := PhysicsRayQueryParameters3D.create(player.eye_position(), node.global_position + Vector3.UP, CollisionLayers.WORLD)
			if not exclude_rids.is_empty():
				ray.exclude = exclude_rids
			if not space.intersect_ray(ray).is_empty():
				continue
		out.append(InteractFocus.make_candidate(
			InteractFocus.Kind.EXIT_DOOR,
			node.global_position + Vector3(0.0, 1.6, 0.0),
			dist,
			EXIT_INTERACT_RANGE,
			i,
			node
		))
	return out


func find_nearest_exit_door() -> int:
	var door_candidates := _exit_door_focus_candidates()
	if door_candidates.is_empty():
		return -1
	var chosen := InteractFocus.pick_for_player(player, door_candidates)
	return int(chosen.get("index", -1))


func resolve_interact_focus() -> Dictionary:
	if not is_instance_valid(player) or fallen or transitioning or get_tree().paused:
		_focused_interact = InteractFocus.empty_result()
		return _focused_interact
	if is_instance_valid(selection) or is_instance_valid(resonance_selection) or is_instance_valid(hammer_selection) or is_instance_valid(rift_selection) or is_instance_valid(keepsake_selection):
		_focused_interact = InteractFocus.empty_result()
		return _focused_interact

	var candidates: Array[Dictionary] = []
	if _orb_ready and is_instance_valid(talent_orb) and talent_orb.player_in_range(player):
		var orb_dist := player.global_position.distance_to(talent_orb.global_position)
		candidates.append(InteractFocus.make_candidate(
			InteractFocus.Kind.TALENT_ORB,
			talent_orb.global_position,
			orb_dist,
			TalentOrb.INTERACT_RANGE,
			-1,
			talent_orb,
			0.25
		))
	if shop_room:
		var pedestal := nearest_shop_pedestal()
		if is_instance_valid(pedestal):
			var ped_dist := player.global_position.distance_to(pedestal.global_position)
			candidates.append(InteractFocus.make_candidate(
				InteractFocus.Kind.SHOP_PEDESTAL,
				pedestal.global_position + Vector3(0.0, 1.0, 0.0),
				ped_dist,
				ShopPedestal.INTERACT_RANGE,
				-1,
				pedestal
			))
	if can_interact_rest():
		var altar: Vector3 = geometry.to_global(geometry.call("rest_position"))
		candidates.append(InteractFocus.make_candidate(
			InteractFocus.Kind.REST_ALTAR,
			altar + Vector3(0.0, 1.0, 0.0),
			player.global_position.distance_to(altar),
			REST_INTERACT_RANGE
		))
	if can_interact_rift_portal() and is_instance_valid(rift_portal):
		var rd := player.global_position - rift_portal.global_position
		candidates.append(InteractFocus.make_candidate(
			InteractFocus.Kind.RIFT_PORTAL,
			rift_portal.global_position + Vector3(0.0, 1.2, 0.0),
			Vector2(rd.x, rd.z).length(),
			rift_portal.interact_radius,
			-1,
			rift_portal
		))
	if can_interact_keepsake_box() and is_instance_valid(keepsake_box):
		var kd := player.global_position - keepsake_box.global_position
		var box_priority := 0.0 if keepsake_box.swap_available else -0.25
		candidates.append(InteractFocus.make_candidate(
			InteractFocus.Kind.KEEPSAKE_BOX,
			keepsake_box.global_position + Vector3(0.0, 1.05, 0.0),
			Vector2(kd.x, kd.z).length(),
			KeepsakeBox.INTERACT_RANGE,
			-1,
			keepsake_box,
			box_priority
		))
	for door_cand in _exit_door_focus_candidates():
		candidates.append(door_cand)

	_focused_interact = InteractFocus.pick_for_player(player, candidates)
	return _focused_interact


func get_focused_interact() -> Dictionary:
	return resolve_interact_focus()


func get_active_interact_prompt() -> Dictionary:
	var focus := resolve_interact_focus()
	var kind := int(focus.get("kind", InteractFocus.Kind.NONE))
	var idx := int(focus.get("index", -1))
	var key := KeyHint.of("interact")
	match kind:
		InteractFocus.Kind.KEEPSAKE_BOX:
			return {
				"kind": kind,
				"index": -1,
				"visible": is_instance_valid(keepsake_box),
				"text": keepsake_box.prompt_text() if is_instance_valid(keepsake_box) else "",
			}
		InteractFocus.Kind.EXIT_DOOR:
			var title := "首领门扉" if rest_room else "下一关门扉"
			if idx >= 0 and idx < exit_door_entries.size():
				var dtitle := _door_display_title(exit_door_entries[idx].get("data", {}))
				if not dtitle.is_empty():
					title = dtitle
			return {
				"kind": kind,
				"index": idx,
				"visible": true,
				"text": "%s · [ %s ] 进入" % [title, key],
			}
		InteractFocus.Kind.RIFT_PORTAL:
			return {
				"kind": kind,
				"index": -1,
				"visible": is_instance_valid(rift_portal),
				"text": rift_portal.prompt_text_for(player) if is_instance_valid(rift_portal) else "",
			}
		InteractFocus.Kind.TALENT_ORB:
			return {"kind": kind, "index": -1, "visible": true, "text": "[ %s ] 领取心智天赋" % key}
		InteractFocus.Kind.REST_ALTAR:
			return {"kind": kind, "index": -1, "visible": true, "text": "[ %s ] 恢复生命" % key}
		InteractFocus.Kind.SHOP_PEDESTAL:
			return {"kind": kind, "index": -1, "visible": true, "text": "[ %s ] 购买" % key}
		_:
			return {"kind": InteractFocus.Kind.NONE, "index": -1, "visible": false, "text": ""}


func _sync_interact_focus() -> void:
	var focus := resolve_interact_focus()
	var focus_kind := int(focus.get("kind", InteractFocus.Kind.NONE))
	var focus_door_idx := int(focus.get("index", -1)) if focus_kind == InteractFocus.Kind.EXIT_DOOR else -1
	if is_instance_valid(keepsake_box):
		var box_focused := focus_kind == InteractFocus.Kind.KEEPSAKE_BOX
		keepsake_box.set_focused(box_focused)
		keepsake_box.set_prompt_visible(box_focused)
	var key := KeyHint.of("interact")
	for i in exit_door_entries.size():
		var entry := exit_door_entries[i]
		var locked := bool(entry.get("locked", false))
		var selected := bool(entry.get("selected", false))
		var door_focused := (i == focus_door_idx) and not locked and not selected and not transitioning
		var portal := entry.get("portal") as ObsidianAstrolabePortal
		if is_instance_valid(portal):
			portal.set_focused(door_focused)
		var base_label := str(entry.get("base_label", ""))
		var label := entry.get("label") as Label3D
		if not base_label.is_empty() and is_instance_valid(label) and not locked and not selected and not transitioning:
			var accent: Color = entry.get("label_accent", Color("cbb37a"))
			if door_focused:
				label.text = base_label if base_label.contains("进入") else "%s · 按 %s 进入" % [base_label, key]
				label.modulate = accent.lerp(Color(1.0, 0.98, 0.92), 0.68)
				label.scale = Vector3.ONE * 1.08
			elif focus_kind != InteractFocus.Kind.NONE:
				label.text = base_label.split(" · ")[0]
				var dim_col := accent.lerp(Color(0.68, 0.72, 0.78), 0.45)
				dim_col.a = 0.65
				label.modulate = dim_col
				label.scale = Vector3.ONE
			else:
				label.text = base_label if base_label.contains("进入") else "%s · 按 %s 进入" % [base_label, key]
				label.modulate = accent.lerp(Color(0.96, 0.94, 0.88), 0.50)
				label.scale = Vector3.ONE


func can_reroll_exit_door(door_index: int) -> bool:
	if not exit_ready or fallen or transitioning or get_tree().paused:
		return false
	if is_instance_valid(selection) or is_instance_valid(resonance_selection) or is_instance_valid(hammer_selection) or is_instance_valid(rift_selection):
		return false
	if door_rerolls_remaining <= 0 or door_index < 0 or door_index >= exit_door_entries.size():
		return false
	var entry := exit_door_entries[door_index]
	if bool(entry.get("locked", false)):
		return false
	var data: Dictionary = entry.get("data", {})
	var reward_val := int(data.get("reward_type", -1))
	if reward_val < 0:
		return false
	var rt := str(data.get("room_type", "combat"))
	return rt == "combat" or rt == "miniboss" or rt == "shop"


func request_reroll_exit_door(door_index: int = -1) -> bool:
	var idx := door_index if door_index >= 0 else find_nearest_exit_door()
	if not can_reroll_exit_door(idx):
		return false
	var entry := exit_door_entries[idx]
	var data: Dictionary = (entry.get("data", {}) as Dictionary).duplicate(true)
	var old_reward := int(data.get("reward_type", -1))
	var blocked_rewards := {}
	for other in exit_door_entries:
		var other_data: Dictionary = other.get("data", {})
		var r_val := int(other_data.get("reward_type", -1))
		if r_val >= 0:
			blocked_rewards[r_val] = true
	var is_mb := bool(data.get("is_miniboss", false))
	var base_pool: Array[int] = []
	if is_mb:
		base_pool = [
			int(DoorRewardMarker.Reward.SLOTH),
			int(DoorRewardMarker.Reward.FEAR),
			int(DoorRewardMarker.Reward.WRATH),
			int(DoorRewardMarker.Reward.SORROW),
			int(DoorRewardMarker.Reward.RESONANCE),
		]
	else:
		base_pool = [
			int(DoorRewardMarker.Reward.SLOTH),
			int(DoorRewardMarker.Reward.FEAR),
			int(DoorRewardMarker.Reward.WRATH),
			int(DoorRewardMarker.Reward.SORROW),
			int(DoorRewardMarker.Reward.RESONANCE),
			int(DoorRewardMarker.Reward.VITALITY),
			int(DoorRewardMarker.Reward.MIND_DUST),
		]
		var owned_cards: Array = player.boons.all_equipped() if is_instance_valid(player) and player.boons != null else []
		if BoonOffers.has_unowned_pride(owned_cards):
			base_pool.append(int(DoorRewardMarker.Reward.PRIDE))
	var candidates: Array[int] = []
	for reward_id in base_pool:
		if not blocked_rewards.has(reward_id):
			candidates.append(reward_id)
	if candidates.is_empty():
		return false
	door_rerolls_remaining -= 1
	room_door_reroll_count += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(run_seed * 197 + (depth + 1) * 7919 + (room_index + 1) * 104729 + (idx + 1) * 3571 + room_door_reroll_count * 65537 + old_reward * 521))
	var new_reward := candidates[rng.randi_range(0, candidates.size() - 1)]
	data["reward_type"] = new_reward
	if data.has("keepsake_guaranteed"):
		var kg := str(data.get("keepsake_guaranteed", ""))
		if kg.is_empty() or KeepsakeCatalog.guaranteed_door_reward(kg) != new_reward:
			data.erase("keepsake_guaranteed")
	if str(data.get("room_type", "combat")) == "shop" and new_reward != int(DoorRewardMarker.Reward.SHOP):
		data["room_type"] = "combat"
	entry["data"] = data
	if idx < exit_door_options.size():
		exit_door_options[idx] = data.duplicate(true)
	var accent := _door_accent_color(data)
	var portal: ObsidianAstrolabePortal = entry.get("portal") as ObsidianAstrolabePortal
	var label: Label3D = entry.get("label")
	var marker: DoorRewardMarker = entry.get("marker")
	if is_instance_valid(portal):
		portal.set_accent(accent)
	if is_instance_valid(label):
		label.modulate = accent.lerp(Color(0.96, 0.94, 0.88), 0.50)
	if is_instance_valid(marker):
		marker.reward = new_reward as DoorRewardMarker.Reward
	var door_node: Node3D = entry.get("node")
	if is_instance_valid(player) and player.boons != null and is_instance_valid(door_node):
		player.boons.feedback(door_node.global_position + Vector3.UP * 2.8, Color("b686f5"), 1.05)
	door_rerolled.emit(self, idx, data.duplicate(true))
	return true


func request_exit_door(door_index: int) -> bool:
	if not exit_ready or fallen or transitioning or get_tree().paused:
		return false
	if door_index < 0 or door_index >= exit_door_entries.size():
		return false
	return _commit_door_choice(door_index)


func _commit_door_choice(door_index: int) -> bool:
	if transitioning or not exit_ready or door_index < 0 or door_index >= exit_door_entries.size():
		return false
	if bool(exit_door_entries[door_index].get("locked", false)):
		return false
	transitioning = true
	chosen_door_index = door_index
	chosen_door = (exit_door_entries[door_index]["data"] as Dictionary).duplicate(true)
	for i in exit_door_entries.size():
		var entry := exit_door_entries[i]
		var portal: ObsidianAstrolabePortal = entry.get("portal") as ObsidianAstrolabePortal
		var label: Label3D = entry.get("label")
		var marker: DoorRewardMarker = entry.get("marker")
		if i == door_index:
			entry["selected"] = true
			if is_instance_valid(portal):
				portal.set_state(ObsidianAstrolabePortal.PortalState.SELECTED)
			if is_instance_valid(label):
				label.text = "穿越门扉…"
				label.visible = true
		else:
			entry["locked"] = true
			entry["selected"] = false
			if is_instance_valid(portal):
				portal.set_state(ObsidianAstrolabePortal.PortalState.LOCKED)
			if is_instance_valid(marker):
				marker.set_dimmed(true)
			if is_instance_valid(label):
				label.text = "已锁定"
				label.modulate = Color(0.45, 0.47, 0.52, 0.78)
				label.visible = true
	exit_requested.emit(self, chosen_door)
	if not campaign and get_tree().current_scene == self:
		_standalone_next.call_deferred()
	return true

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(revive_sequence):
		return
	if event.is_action_pressed("interact"):
		var focus := resolve_interact_focus()
		match int(focus.get("kind", InteractFocus.Kind.NONE)):
			InteractFocus.Kind.TALENT_ORB:
				claim_talent()
				get_viewport().set_input_as_handled()
				return
			InteractFocus.Kind.SHOP_PEDESTAL:
				if request_shop_purchase():
					get_viewport().set_input_as_handled()
					return
			InteractFocus.Kind.REST_ALTAR:
				if request_rest():
					get_viewport().set_input_as_handled()
					return
			InteractFocus.Kind.RIFT_PORTAL:
				if request_rift_interact():
					get_viewport().set_input_as_handled()
					return
			InteractFocus.Kind.KEEPSAKE_BOX:
				if request_keepsake_box_interact():
					get_viewport().set_input_as_handled()
					return
			InteractFocus.Kind.EXIT_DOOR:
				if request_exit_door(int(focus.get("index", -1))):
					get_viewport().set_input_as_handled()
					return
			InteractFocus.Kind.NONE:
				if _rift_portal_in_interact_context() and is_rift_portal_combat_locked():
					request_rift_interact()
					get_viewport().set_input_as_handled()
					return
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		if not fallen and not get_tree().paused:
			var near_door := find_nearest_exit_door() if exit_ready else -1
			if near_door >= 0 and can_reroll_exit_door(near_door):
				if request_reroll_exit_door(near_door):
					get_viewport().set_input_as_handled()
			elif shop_room and can_reroll_shop() and nearest_shop_pedestal() != null:
				if request_shop_reroll():
					get_viewport().set_input_as_handled()

func retry() -> void:
	if not fallen:
		return
	if campaign:
		retry_requested.emit(self)
	elif get_tree().current_scene == self:
		get_tree().paused = false
		get_tree().reload_current_scene.call_deferred()

func request_hub() -> void:
	hub_requested.emit(self)

func request_title() -> void:
	title_requested.emit(self)

func cancel_exit_transition() -> void:
	transitioning = false
	chosen_door.clear()
	chosen_door_index = -1
	if exit_ready:
		_unlock_gate()


func request_exit() -> bool:
	if not exit_ready or fallen or transitioning or get_tree().paused:
		return false
	var idx := find_nearest_exit_door()
	if idx < 0:
		return false
	return _commit_door_choice(idx)

func _standalone_next() -> void:
	var next_realm := realm
	var suffix := "1"
	match room_index:
		0:
			suffix = "2"
		1:
			suffix = "boss" if deprivations.has(PsycheFragments.SLOTH) else "rest"
		2:
			suffix = "boss"
		_:
			next_realm = realm+1
	if next_realm >= REALMS.size():
		transitioning = false
		return
	var path := "res://maps/realms/%s_%s.tscn" % [REALMS[next_realm],suffix]
	if not ResourceLoader.exists(path):
		transitioning = false
		return
	var next := (load(path) as PackedScene).instantiate() as RealmStage
	next.configure_run(depth,deprivations,player.fragments.shards,player.health.health,player.boons.all_equipped(),player.boons.export_levels())
	next.difficulty_multiplier = difficulty_multiplier
	next.hp_multiplier = hp_multiplier
	next.tempo_multiplier = tempo_multiplier
	next.run_seed = run_seed
	next.rerolls_remaining = rerolls_remaining
	next.door_rerolls_remaining = door_rerolls_remaining
	get_tree().root.add_child(next)
	get_tree().current_scene = next
	queue_free()

func _on_player_died(_source: Node) -> void:
	if fallen:
		return
	if is_instance_valid(revive_sequence):
		_cancel_revive_sequence()
	fallen = true
	_death_hub_routed = false
	if orb_spawn_state == OrbSpawnState.IMPACT_HOLD:
		orb_spawn_state = OrbSpawnState.NONE
	_boss_impact_holding = false
	HitStop.restore()
	_clear_arrival_vfx()
	if is_instance_valid(hud):
		if is_instance_valid(hud.room_clear_feedback):
			hud.room_clear_feedback.cancel()
		hud.set_cinematic_hidden(true)
	if is_instance_valid(edict_overlay):
		edict_overlay.visible = false
	if geometry != null and geometry.has_method("stop_audio"):
		geometry.call("stop_audio")
	if is_instance_valid(selection):
		selection.dismiss_for_transition()
	if is_instance_valid(resonance_selection) and resonance_selection != selection:
		resonance_selection.dismiss_for_transition()
	if is_instance_valid(hammer_selection) and hammer_selection != selection:
		hammer_selection.dismiss_for_transition()
	if is_instance_valid(rift_selection):
		rift_selection.dismiss_for_transition()
	get_tree().paused = false
	var cause: StringName = &"combat"
	if player.health.last_damage_context.get("environmental_fatal",false) or player.health.last_damage_context.get("environmental_penalty",false):
		cause = StringName(player.health.last_damage_context.get("tag",&"environment"))
	player_fallen.emit(self,cause)
	_start_death_shatter(cause)


func is_reviving() -> bool:
	return is_instance_valid(revive_sequence)


## A lethal hit was converted into HP by a revival talent/keepsake instead of death.
## Health already restored HP and granted its revival invulnerability; play the
## death shatter -> reassembly cinematic before handing control back.
func _on_lethal_prevented(restored: float, context: Dictionary) -> void:
	if not campaign or fallen or transitioning or restored <= 0.0:
		return
	if is_instance_valid(revive_sequence) or not is_instance_valid(player):
		return
	if context.get("environmental_penalty", false):
		# Revived void fall: keep the abyss plunge death presentation from the
		# falling position, then return the player to solid ground for the
		# reassembly handoff.
		var boundary := _revive_void_boundary()
		if boundary != null:
			_start_revive_cinematic(&"abyss", boundary)
			return
		_start_revive_cinematic.call_deferred()
		return
	_start_revive_cinematic()


func _revive_void_boundary() -> RealmVoid:
	if geometry != null:
		var value: Variant = geometry.get("void_fall")
		if value is RealmVoid:
			return value as RealmVoid
	return null


func _start_revive_cinematic(cause: StringName = &"combat", boundary: RealmVoid = null) -> void:
	if is_instance_valid(revive_sequence) or not is_instance_valid(player) or not player.is_inside_tree():
		return
	if boundary != null:
		boundary.begin_revive_hold()
	HitStop.restore()
	_revive_prev_mouse_mode = Input.mouse_mode
	revive_sequence = PlayerReviveSequence.new()
	add_child(revive_sequence)
	revive_sequence.completed.connect(_on_revive_sequence_completed)
	if not revive_sequence.begin(player, cause, boundary):
		if boundary != null:
			boundary.cancel_revive_hold()
		revive_sequence.queue_free()
		revive_sequence = null
		return
	# Input stays locked for the whole shatter + reassembly; hold revival
	# invulnerability through it and keep a short grace after control returns.
	player.health.grant_revival_invulnerability(
		PlayerReviveSequence.total_duration(cause) + PlayerReviveSequence.POST_REVIVE_GRACE)
	if is_instance_valid(hud):
		hud.set_cinematic_hidden(true)
		if is_instance_valid(hud.pause_menu):
			hud.pause_menu.set_input_blocked(true)


func _on_revive_sequence_completed() -> void:
	if is_instance_valid(revive_sequence):
		revive_sequence.queue_free()
	revive_sequence = null
	if is_instance_valid(hud):
		if is_instance_valid(hud.pause_menu):
			hud.pause_menu.set_input_blocked(false)
		hud.set_cinematic_hidden(false)
	Input.mouse_mode = _revive_prev_mouse_mode


func _cancel_revive_sequence() -> void:
	if not is_instance_valid(revive_sequence):
		return
	var sequence := revive_sequence
	revive_sequence = null
	sequence.cancel()
	# The cancelled cinematic may have hidden the HUD and blocked pause input;
	# reset both so the caller can decide the next presentation state.
	if is_instance_valid(hud):
		if is_instance_valid(hud.pause_menu):
			hud.pause_menu.set_input_blocked(false)
		hud.set_cinematic_hidden(false)
	Input.mouse_mode = _revive_prev_mouse_mode


func _start_death_shatter(cause: StringName) -> void:
	if is_instance_valid(death_shatter):
		return
	death_shatter = PlayerDeathShatter.new()
	add_child(death_shatter)
	death_shatter.completed.connect(_on_death_shatter_completed, CONNECT_ONE_SHOT)
	if not death_shatter.begin(player, cause):
		_on_death_shatter_completed()


func _on_death_shatter_completed() -> void:
	if _death_hub_routed:
		return
	_death_hub_routed = true
	HitStop.restore()
	Engine.time_scale = 1.0
	hub_requested.emit(self)
	if not campaign and is_inside_tree() and get_tree().current_scene == self and hub_requested.get_connections().is_empty():
		var hub_scene := load("res://levels/stasis_hub/stasis_hub.tscn") as PackedScene
		if hub_scene != null:
			var hub := hub_scene.instantiate() as StasisHub
			hub.hub_reason = "post_death"
			var tree := get_tree()
			tree.paused = false
			tree.root.add_child(hub)
			tree.current_scene = hub
			queue_free()

func objective_text() -> String:
	if fallen:
		return "心智破碎 · 回归静滞之门"
	if transitioning:
		return "穿越门扉…"
	if rift_room:
		if rift_reward_claimed:
			return "潜意识裂隙 · 契约已立 · 穿过归返单门按 %s" % KeyHint.of("interact")
		return "潜意识裂隙 · 靠近碎镜按 %s 开启 3 选 1 混沌契约" % KeyHint.of("interact")
	if rest_room:
		if rest_used:
			return "心绪已平复 · 前往首领门扉按 %s" % KeyHint.of("interact")
		return "静息石座 · 靠近后按 %s 恢复 50%% 最大生命" % KeyHint.of("interact")
	if shop_room:
		if all_shop_sold_out():
			return "皇冠补给站 · 货架已售罄 · 前往门扉按 %s" % KeyHint.of("interact")
		return "皇冠补给站 · 靠近陈列柱按 %s 购买补给，或直接穿门离开" % KeyHint.of("interact")
	if exit_ready:
		if exit_door_entries.size() > 1:
			return "选择下一房门扉 · 靠近后按 %s" % KeyHint.of("interact")
		return "前往门扉 · 靠近后按 %s" % KeyHint.of("interact")
	if awaiting_entry_boon:
		return "触碰初始天赋球 · 按 %s 选择起始赐福" % KeyHint.of("interact")
	if boss_defeated and not cleared:
		return "拾取%s · 走近获得独立能力" % PsycheShardPickup.TITLES[realm]
	if cleared:
		match room_reward:
			DoorRewardMarker.Reward.RESONANCE:
				return "触碰心智共振 · 强化已有赐福"
			DoorRewardMarker.Reward.VITALITY:
				return "汲取意志扩容 · 生命上限 +25"
			DoorRewardMarker.Reward.MIND_DUST:
				return "收取思绪尘 · 局内货币 +100"
			DoorRewardMarker.Reward.PRIDE:
				return "领取皇冠律令 · 傲慢加速"
			DoorRewardMarker.Reward.RIFT:
				return "触碰潜意识裂隙"
			DoorRewardMarker.Reward.HAMMER:
				return "领取认知重铸锤"
			_:
				return "接受心魔的馈赠"
	if boss_room:
		return "击败聚合体 · 留意招式间隙"
	if awaiting_crossing_advance():
		return "穿过悬钟下方，前往断桥" if current_wave() == 1 else "跳过断口或走两翼，前往后殿"
	if awaiting_court_advance():
		if _court_route.ordinary_layout == 1:
			return "穿过水庭，前往送别钟下"
		return "踏入环廊，穿过前方浅水" if current_wave() == 1 else "越过环廊，前往对岸"
	if awaiting_yard_advance():
		return "穿过金色刻线，进入配重庭" if current_wave() == 1 else "绕过钟楼，前往大钟下方"
	if awaiting_deep_kiln():
		if _kiln_route.furnace_terraces:
			return "穿过炉门，进入熔渣渠" if current_wave() == 1 else "越过熔渣渠，登上炉喉台"
		if living_enemies() == 0:
			return "绕过炉芯进入深炉区"
		return "外炉区 · 守卫 %d" % living_enemies()
	if is_miniboss:
		if is_instance_valid(miniboss_champion) and not miniboss_champion.health.is_dead():
			return "精英试炼 · 击倒 %s · 剩余 %d" % [miniboss_champion.miniboss_title, living_enemies()]
		return "精英试炼 · 清剿侧翼护卫 · 剩余 %d" % living_enemies()
	return "击碎领域守卫 · 剩余 %d" % living_enemies()

func _build_world() -> void:
	var preset := MonumentOptics.realm_preset(REALMS[realm] if realm >= 0 and realm < REALMS.size() else "sloth")
	var world := WorldEnvironment.new()
	world.name = "RealmEnvironment"
	var environment := preload("res://environments/default_env.tres").duplicate() as Environment
	MonumentOptics.configure_environment(environment, preset["env"])
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "RealmSun"
	MonumentOptics.configure_sun(sun, preset["sun_rot"], preset["sun_color"], preset["sun_energy"])
	add_child(sun)
	MonumentOptics.add_reflection_probe(self)
	if realm == 0:
		# Keep the shaft off the ordinary rooms' dial, retaining light on the causeway.
		var offset_light := geometry is SlothRealm and not (geometry as SlothRealm).boss_arena
		MonumentOptics.add_volumetric_shaft(
			self, Vector3(-16, 19, -9) if offset_light else Vector3(-4, 18, -18), Vector3(0.5, 0, 3),
			Color("ffd59c"), 12.5, 2.1 if offset_light else 4.5, 52.0, 30.0, true
		)
		var cool_rim := DirectionalLight3D.new()
		cool_rim.name = "SkyBounceRim"
		cool_rim.rotation_degrees = Vector3(-32.0, 142.0, 0.0)
		cool_rim.light_color = Color("7aa8db")
		cool_rim.light_energy = 0.36
		cool_rim.shadow_enabled = false
		add_child(cool_rim)

func get_standard_navigation_map() -> RID:
	if _standard_nav_map.is_valid():
		return _standard_nav_map
	if is_instance_valid(_region):
		return _region.get_navigation_map()
	return RID()


func get_boss_navigation_map() -> RID:
	return _boss_nav_map if _boss_nav_map.is_valid() else RID()


func get_navigation_map_for_actor(actor: Enemy) -> RID:
	if actor == null or actor.is_flying:
		return RID()
	if actor.is_boss:
		if boss_room and not _needs_ground_boss_nav_map():
			return RID()
		if _boss_nav_map.is_valid() and is_instance_valid(_boss_region) \
				and _boss_region.navigation_mesh != null \
				and _boss_region.navigation_mesh.get_polygon_count() > 0:
			return _boss_nav_map
	return get_standard_navigation_map()


func _cleanup_boss_nav_map() -> void:
	if is_instance_valid(_boss_region):
		_boss_region.set_navigation_map(RID())
	if _boss_nav_map.is_valid():
		NavigationServer3D.free_rid(_boss_nav_map)
		_boss_nav_map = RID()


func _cleanup_standard_nav_links() -> void:
	for link in _standard_nav_links:
		if is_instance_valid(link):
			link.set_navigation_map(RID())
	_standard_nav_links.clear()


func _wire_standard_nav_links() -> void:
	_cleanup_standard_nav_links()
	if not _standard_nav_map.is_valid():
		return
	var search_root: Node = geometry if is_instance_valid(geometry) else self
	for node in search_root.find_children("*", "NavigationLink3D", true, false):
		var link := node as NavigationLink3D
		if link == null:
			continue
		link.force_update_transform()
		link.set_navigation_map(_standard_nav_map)
		_standard_nav_links.append(link)


func get_navigation_links() -> Array[NavigationLink3D]:
	return _standard_nav_links


func _mark_static_nav_props() -> void:
	var static_roots: Array[Node] = []
	if is_instance_valid(gate):
		static_roots.append(gate)
	for ped in shop_pedestals:
		if is_instance_valid(ped):
			static_roots.append(ped)
	if is_instance_valid(keepsake_box):
		static_roots.append(keepsake_box)
	for root in static_roots:
		if root is Node3D:
			(root as Node3D).force_update_transform()
		if root is StaticBody3D and not root.is_in_group("navigation_geometry"):
			root.add_to_group("navigation_geometry")
		for child in root.find_children("*", "StaticBody3D", true, false):
			if not child.is_in_group("navigation_geometry"):
				child.add_to_group("navigation_geometry")


func _needs_ground_boss_nav_map() -> bool:
	if not boss_room or realm < 0 or realm >= BOSSES.size():
		return false
	return GROUND_BOSS_CAPSULE_RADII.has(BOSSES[realm])


func get_navigation_regions() -> Array[NavigationRegion3D]:
	return _nav_regions


func _bake_navigation() -> void:
	_cleanup_standard_nav_links()
	_cleanup_boss_nav_map()
	_nav_regions.clear()
	_dirty_nav_regions.clear()
	_mark_static_nav_props()
	if is_instance_valid(geometry):
		geometry.force_update_transform()

	var region_aabbs: Array[AABB] = []
	if is_instance_valid(geometry) and geometry.has_method("navigation_region_aabbs"):
		var raw_aabbs = geometry.call("navigation_region_aabbs")
		if raw_aabbs is Array:
			for box in raw_aabbs:
				if box is AABB:
					region_aabbs.append(box as AABB)

	var geo_offset := geometry.position if is_instance_valid(geometry) else Vector3.ZERO
	if region_aabbs.is_empty():
		_region = _create_standard_nav_region("NavigationRegion", AABB())
		_nav_regions.append(_region)
	else:
		for i in region_aabbs.size():
			var box := region_aabbs[i]
			box.position += geo_offset
			var reg_name := "NavigationRegion" if i == 0 else "NavigationRegion_%d" % i
			var reg := _create_standard_nav_region(reg_name, box)
			if i == 0:
				_region = reg
			_nav_regions.append(reg)

	_standard_nav_map = _region.get_navigation_map()
	if _standard_nav_map.is_valid():
		NavigationServer3D.map_set_cell_size(_standard_nav_map, GroundLocomotion3D.STANDARD_CELL_SIZE)
		NavigationServer3D.map_set_cell_height(_standard_nav_map, GroundLocomotion3D.STANDARD_CELL_HEIGHT)
	for reg in _nav_regions:
		reg.force_update_transform()
		reg.bake_navigation_mesh(false)
	_wire_standard_nav_links()
	if _standard_nav_map.is_valid():
		NavigationServer3D.map_force_update(_standard_nav_map)

	if _needs_ground_boss_nav_map():
		var boss_key: String = BOSSES[realm]
		var boss_radius := float(GROUND_BOSS_CAPSULE_RADII.get(boss_key, -1.0))
		_boss_nav_map = NavigationServer3D.map_create()
		NavigationServer3D.map_set_up(_boss_nav_map, Vector3.UP)
		NavigationServer3D.map_set_cell_size(_boss_nav_map, GroundLocomotion3D.BOSS_CELL_SIZE)
		NavigationServer3D.map_set_cell_height(_boss_nav_map, GroundLocomotion3D.BOSS_CELL_HEIGHT)
		NavigationServer3D.map_set_active(_boss_nav_map, true)

		_boss_region = NavigationRegion3D.new()
		_boss_region.name = "BossNavigationRegion"
		var boss_nav := NavigationMesh.new()
		boss_nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
		boss_nav.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
		boss_nav.geometry_source_group_name = "navigation_geometry"
		boss_nav.geometry_collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMY_TERRAIN_BOUNDARY
		GroundLocomotion3D.apply_boss_nav_mesh_params(boss_nav, boss_radius)
		_boss_region.navigation_mesh = boss_nav
		_boss_region.set_navigation_map(_boss_nav_map)
		add_child(_boss_region)
		_boss_region.set_navigation_map(_boss_nav_map)
		_boss_region.force_update_transform()
		_boss_region.bake_navigation_mesh(false)
		if _standard_nav_map.is_valid():
			NavigationServer3D.map_force_update(_standard_nav_map)
		NavigationServer3D.map_force_update(_boss_nav_map)

	_wire_dynamic_navigation_sources()


func _create_standard_nav_region(reg_name: String, bake_aabb: AABB) -> NavigationRegion3D:
	var reg := NavigationRegion3D.new()
	reg.name = reg_name
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nav.geometry_source_group_name = "navigation_geometry"
	nav.geometry_collision_mask = CollisionLayers.WORLD | CollisionLayers.ENEMY_TERRAIN_BOUNDARY
	GroundLocomotion3D.apply_standard_nav_mesh_params(nav)
	if bake_aabb.size != Vector3.ZERO:
		# Recast insets each tile's baked polygons by ceil(border_size / cell_size) * cell_size
		# around filter_baking_aabb. Pad X/Z by that exact quantized border so adjacent
		# NavigationRegion3D tiles meet flush on the split planes and stitch seamlessly.
		var border_pad := ceilf(nav.border_size / nav.cell_size) * nav.cell_size
		var padded := AABB(
			Vector3(bake_aabb.position.x - border_pad, bake_aabb.position.y, bake_aabb.position.z - border_pad),
			Vector3(bake_aabb.size.x + border_pad * 2.0, bake_aabb.size.y, bake_aabb.size.z + border_pad * 2.0)
		)
		nav.filter_baking_aabb = padded
	reg.navigation_mesh = nav
	add_child(reg)
	return reg


func _wire_dynamic_navigation_sources() -> void:
	if not is_instance_valid(geometry):
		return
	for node in geometry.find_children("*", "", true, false):
		if node is FearFlipTile and _standard_nav_map.is_valid():
			(node as FearFlipTile).set_navigation_map(_standard_nav_map)
		if not node.is_in_group("navigation_geometry"):
			continue
		if node.has_signal("flipped"):
			var on_flip := Callable(self, "request_navigation_rebake").bind(node)
			if not node.is_connected("flipped", on_flip):
				node.connect("flipped", on_flip)
		if node.has_signal("restored"):
			var on_restore := Callable(self, "request_navigation_rebake").bind(node)
			if not node.is_connected("restored", on_restore):
				node.connect("restored", on_restore)


func request_navigation_rebake(source: Node = null) -> void:
	if fallen or transitioning or not is_instance_valid(_region):
		return
	if source is Node3D and _nav_regions.size() > 1:
		var local_pos := to_local((source as Node3D).global_position)
		var matched := false
		for reg in _nav_regions:
			if not is_instance_valid(reg) or reg.navigation_mesh == null:
				continue
			var aabb := reg.navigation_mesh.filter_baking_aabb
			if aabb.size == Vector3.ZERO or aabb.grow(3.5).has_point(local_pos):
				if reg not in _dirty_nav_regions:
					_dirty_nav_regions.append(reg)
				matched = true
		if not matched:
			for reg in _nav_regions:
				if is_instance_valid(reg) and reg not in _dirty_nav_regions:
					_dirty_nav_regions.append(reg)
	else:
		for reg in _nav_regions:
			if is_instance_valid(reg) and reg not in _dirty_nav_regions:
				_dirty_nav_regions.append(reg)
	_nav_rebake_dirty = true
	set_physics_process(true)

func _build_gate() -> void:
	_exit_anchor = geometry.call("exit_position") if geometry.has_method("exit_position") else Vector3(0, 0, -20)
	_sealed_portal = ObsidianAstrolabePortal.new()
	_sealed_portal.name = "ExitGate"
	_sealed_portal.position = _exit_anchor
	var sealed_accent := Color("c4a268") if realm == 0 else Color("9882c4")
	_sealed_portal.configure(
		ObsidianAstrolabePortal.Preset.COMBAT_DOOR,
		_portal_realm_id(),
		sealed_accent,
		ObsidianAstrolabePortal.PortalState.LOCKED,
		0.0
	)
	_sealed_gate = _sealed_portal
	gate = _sealed_gate
	add_child(_sealed_gate)
	_gate_label = Label3D.new()
	_gate_label.name = "SealedGateLabel"
	_sealed_gate_label = _gate_label
	_gate_label.text = "下一关门扉 · %s" % ("击败聚合体并拾取碎片后开启" if boss_room else "击碎守卫并领取馈赠后开启")
	_gate_label.position = _sealed_portal.status_label_position()
	_gate_label.font_size = 34
	_gate_label.pixel_size = 0.0046
	_gate_label.outline_size = 11
	_gate_label.outline_modulate = Color(0.03, 0.04, 0.06, 0.98)
	_gate_label.modulate = Color(0.76, 0.74, 0.70, 0.88)
	_gate_label.double_sided = true
	gate.add_child(_gate_label)


func _probe_walkable_floor(
	candidates: Array[Vector3],
	fallback: Vector3,
	footprint_radius := 0.0,
	clearance_radius := 0.0,
	max_step_delta := INF
) -> Vector3:
	if not is_inside_tree() or get_world_3d() == null:
		return fallback
	var space := get_world_3d().direct_space_state
	var ray_top := 2.5 if footprint_radius > 0.0 else 4.0
	var min_normal_y := 0.75 if footprint_radius > 0.0 else 0.7
	var clearance_shape: CylinderShape3D = null
	if clearance_radius > 0.0:
		clearance_shape = CylinderShape3D.new()
		clearance_shape.radius = clearance_radius
		clearance_shape.height = 1.8
	for cand in candidates:
		var from := to_global(Vector3(cand.x, cand.y + ray_top, cand.z))
		var to := to_global(Vector3(cand.x, cand.y - 6.0, cand.z))
		var ray := PhysicsRayQueryParameters3D.create(from, to, CollisionLayers.WORLD)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		if (hit["normal"] as Vector3).y < min_normal_y:
			continue
		var local_hit := to_local(hit["position"] as Vector3)
		if absf(local_hit.y - cand.y) > max_step_delta:
			continue
		if footprint_radius > 0.0:
			var rim_ok := true
			for i in 8:
				var ang := float(i) * (TAU / 8.0)
				var rx := cand.x + cos(ang) * footprint_radius
				var rz := cand.z + sin(ang) * footprint_radius
				var rim_ray := PhysicsRayQueryParameters3D.create(
					to_global(Vector3(rx, local_hit.y + 1.5, rz)),
					to_global(Vector3(rx, local_hit.y - 4.0, rz)),
					CollisionLayers.WORLD
				)
				var rim_hit := space.intersect_ray(rim_ray)
				if rim_hit.is_empty() or (rim_hit["normal"] as Vector3).y < 0.7:
					rim_ok = false
					break
				var rim_local_y := to_local(rim_hit["position"] as Vector3).y
				if absf(rim_local_y - local_hit.y) > 0.08:
					rim_ok = false
					break
			if not rim_ok:
				continue
		if clearance_shape != null:
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = clearance_shape
			sq.collision_mask = CollisionLayers.WORLD
			sq.transform = Transform3D(Basis.IDENTITY, to_global(Vector3(cand.x, local_hit.y + 1.05, cand.z)))
			if not space.intersect_shape(sq, 1).is_empty():
				continue
		return Vector3(cand.x, local_hit.y, cand.z)
	return fallback


func _rift_portal_base_spawn() -> Vector3:
	if geometry != null and geometry.has_method("player_spawn"):
		return geometry.call("player_spawn")
	if is_instance_valid(player):
		return Vector3(player.position.x, player.position.y - 0.1, player.position.z)
	return Vector3(0.0, 0.0, 12.0)


func _collect_rift_spawn_points() -> Array[Vector3]:
	var raw: Array[Vector3] = []
	if geometry != null:
		if geometry is SlothRealm:
			var sloth := geometry as SlothRealm
			raw.append_array(sloth.wave_spawn_points())
			if sloth.counterweight_yard:
				raw.append_array(sloth.middle_spawn_points())
				raw.append_array(sloth.rear_spawn_points())
		elif geometry.has_method("spawn_points"):
			var pts: Variant = geometry.call("spawn_points")
			if pts is Array:
				for p in pts:
					if p is Vector3:
						raw.append(p)
		if geometry is FearRealm and (geometry as FearRealm).broken_crossing:
			var crossing := geometry as FearRealm
			for w in 3:
				raw.append_array(crossing.crossing_points(w, 0.0))
		if geometry is SorrowRealm:
			var court := geometry as SorrowRealm
			if court.ordinary_layout == 2:
				raw.append_array(court.rear_spawn_points())
			if court.ordinary_layout > 0:
				for w in 3:
					raw.append_array(court.court_wave_points(w))
		if geometry is WrathRealm:
			var kiln := geometry as WrathRealm
			if kiln.divided_kiln or kiln.furnace_terraces:
				for w in [1, 2]:
					raw.append_array(kiln.encounter_wave_points(w))
	var deduped: Array[Vector3] = []
	for pt in raw:
		var dup := false
		for existing in deduped:
			if Vector2(existing.x - pt.x, existing.z - pt.z).length() < 0.5 and absf(existing.y - pt.y) < 0.8:
				dup = true
				break
		if not dup:
			deduped.append(pt)
	return deduped


func _rift_portal_resolver_context() -> Dictionary:
	var base_spawn := _rift_portal_base_spawn()
	var avoid: Array[Vector3] = []
	if campaign and depth == 0 and room_index == 0 and not boss_room and not rest_room and not shop_room and not rift_room:
		var axis_flat := Vector3(_exit_anchor.x - base_spawn.x, 0.0, _exit_anchor.z - base_spawn.z)
		var dir := axis_flat.normalized() if axis_flat.length() >= 1.0 else Vector3(0.0, 0.0, -1.0)
		avoid.append(base_spawn + dir * 3.4)
	var rest_pos := Vector3(0.0, 0.0, -2.0)
	if geometry != null and geometry.has_method("rest_position"):
		rest_pos = geometry.call("rest_position")
	if rest_room or shop_room:
		avoid.append(rest_pos)
		if shop_room:
			for off in SHOP_PEDESTAL_OFFSETS:
				avoid.append(rest_pos + off)
			for ped in shop_pedestals:
				if is_instance_valid(ped):
					avoid.append(ped.position)
	var door_positions: Array[Vector3] = []
	for node in exit_door_nodes:
		if is_instance_valid(node):
			door_positions.append(node.position)
	var nav_map: RID = _region.get_navigation_map() if is_instance_valid(_region) else RID()
	var nav_poly_count: int = _region.navigation_mesh.get_polygon_count() if is_instance_valid(_region) and _region.navigation_mesh != null else 0
	return {
		"run_seed": run_seed,
		"depth": depth,
		"room_index": room_index,
		"realm": realm,
		"scene_path": scene_file_path,
		"player_spawn": base_spawn,
		"exit_anchor": _exit_anchor,
		"exit_door_count": exit_door_options.size(),
		"exit_door_positions": door_positions,
		"spawn_points": _collect_rift_spawn_points(),
		"rest_or_shop": rest_room or shop_room,
		"rest_position": rest_pos,
		"avoid_positions": avoid,
		"nav_map": nav_map,
		"nav_polygon_count": nav_poly_count,
	}


func _resolve_floor_rift_portal_placement() -> Dictionary:
	return RiftPortalSpawnResolver.resolve(self, _rift_portal_resolver_context())


func _resolve_floor_rift_portal_position() -> Vector3:
	return _resolve_floor_rift_portal_placement()["position"]


func is_rift_portal_combat_locked() -> bool:
	if rift_room or rest_room or shop_room:
		return false
	return not cleared or awaiting_entry_boon or has_pending_waves() or living_enemies() > 0


func _sync_rift_portal_state() -> void:
	if not is_instance_valid(rift_portal):
		return
	rift_portal.set_combat_locked(is_rift_portal_combat_locked())
	if is_instance_valid(player):
		rift_portal.refresh_for_player(player)


func _build_floor_rift_portal() -> void:
	if is_instance_valid(rift_portal):
		return
	rift_portal = RiftPortal.new()
	rift_portal.name = "SubconsciousRiftPortal"
	rift_portal.altar_mode = false
	rift_portal.free_entry = keepsake_free_rift
	rift_portal.combat_locked = is_rift_portal_combat_locked()
	# Initial placement approximates the deterministically chosen progression zone;
	# once Jolt & NavMesh flush on the first physics ticks, the resolver snaps and
	# validates full plinth footprint, hazard exclusion, and NavMesh reachability.
	rift_portal.position = RiftPortalSpawnResolver.preview_initial_position(_rift_portal_resolver_context())
	_rift_portal_ground_pending = true
	_rift_portal_ground_wait_frames = 0
	rift_portal_spawn_info = {}
	add_child(rift_portal)
	_sync_rift_portal_state()


func _build_rift_altar() -> void:
	if is_instance_valid(rift_portal):
		return
	var altar_pos := Vector3(0.0, 0.0, -2.0)
	if geometry != null and geometry.has_method("rest_position"):
		altar_pos = geometry.call("rest_position")
	rift_portal = RiftPortal.new()
	rift_portal.name = "SubconsciousRiftAltar"
	rift_portal.altar_mode = true
	rift_portal.consumed = rift_reward_claimed
	rift_portal.position = altar_pos
	add_child(rift_portal)


func _rift_portal_in_interact_context() -> bool:
	if not is_instance_valid(rift_portal) or rift_portal.consumed:
		return false
	if fallen or transitioning or get_tree().paused:
		return false
	if is_instance_valid(selection) or is_instance_valid(resonance_selection) or is_instance_valid(hammer_selection) or is_instance_valid(rift_selection):
		return false
	return rift_portal.is_in_range(player)


func can_interact_rift_portal() -> bool:
	if not _rift_portal_in_interact_context():
		return false
	return not is_rift_portal_combat_locked()


func request_rift_interact() -> bool:
	if not _rift_portal_in_interact_context():
		return false
	if is_rift_portal_combat_locked():
		_sync_rift_portal_state()
		rift_portal.try_enter(player)
		notify_rift_rejected(RiftPortal.COMBAT_LOCKED_MESSAGE)
		return false
	if rift_room:
		open_rift_picker()
		return true
	var pre_hp := player.health.health if is_instance_valid(player) and player.health != null else -1.0
	var res := rift_portal.try_enter(player)
	if not bool(res.get("ok", false)):
		notify_rift_rejected(String(res.get("message", RiftPortal.REJECT_MESSAGE)))
		return true
	_rift_entry_rollback_hp = pre_hp
	if campaign:
		transitioning = true
		rift_portal_entered.emit(self)
	else:
		rift_portal_entered.emit(self)
		open_rift_picker()
	return true


func rollback_rift_portal_entry() -> void:
	transitioning = false
	if _rift_entry_rollback_hp > 0.0 and is_instance_valid(player) and player.health != null:
		player.health.health = clampf(_rift_entry_rollback_hp, 1.0, player.health.max_health)
	_rift_entry_rollback_hp = -1.0
	if is_instance_valid(rift_portal):
		rift_portal.mark_consumed(false)
		_sync_rift_portal_state()


func _roll_deterministic_rift_offers() -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(run_seed * 131 + (depth + 1) * 7919 + (room_index + 1) * 104729 + rift_reroll_count * 65537 + 0x51F7))
	return player.boons.rift.roll_offers(rng, 3, keepsake_rift_rarity_bonus)


func open_rift_picker(custom_offers: Array[Dictionary] = []) -> Node:
	if fallen or not is_instance_valid(player) or is_instance_valid(rift_selection):
		return rift_selection
	var offers: Array[Dictionary] = []
	if not custom_offers.is_empty():
		for entry in custom_offers:
			offers.append(entry.duplicate(true))
	else:
		offers = _roll_deterministic_rift_offers()
	rift_picker_requested.emit(self, offers, rerolls_remaining, "潜意识裂隙  //  混沌契约")
	return rift_selection


func attach_rift_picker(picker: Node) -> void:
	if not is_instance_valid(picker):
		return
	rift_selection = picker
	if picker.has_signal("chosen") and not picker.is_connected("chosen", _on_rift_offer_chosen):
		picker.connect("chosen", _on_rift_offer_chosen)
	if picker.has_signal("reroll_requested") and not picker.is_connected("reroll_requested", _reroll_rift_offers):
		picker.connect("reroll_requested", _reroll_rift_offers)


func _on_rift_offer_chosen(offer: Dictionary) -> void:
	rift_selection = null
	if fallen or not is_instance_valid(player):
		return
	var entry := player.boons.rift.accept_offer(offer)
	if entry.is_empty():
		return
	rift_reward_claimed = true
	if is_instance_valid(rift_portal):
		rift_portal.mark_consumed(true)
	_sync_warnings()
	rift_offer_accepted.emit(self, entry)
	if rift_room:
		_unlock_gate("归返主线门扉\n靠近后按 %s 返回" % KeyHint.of("interact"))


func _reroll_rift_offers() -> void:
	if rerolls_remaining <= 0 or not is_instance_valid(rift_selection) or not is_instance_valid(player):
		return
	rerolls_remaining -= 1
	rift_reroll_count += 1
	reroll_spent.emit(self)
	var fresh := _roll_deterministic_rift_offers()
	if rift_selection.has_method("update_offers"):
		rift_selection.call("update_offers", fresh, rerolls_remaining)


func notify_rift_rejected(message: String) -> void:
	rift_entry_rejected.emit(self, message)
