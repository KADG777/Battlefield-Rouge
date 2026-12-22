class_name Weapon
extends Node3D
## Player firearm component. Owns hitscan, fan hammer, spin-up/overheat,
## continuous beam firing, and weapon-level scaling via an explicit ActionState.

enum ActionState { IDLE, RELOADING, FAN_HAMMER, SPINNING_UP, BEAMING, OVERHEATED }

signal fired
signal ammo_changed(current: int, reserve: int)
signal reload_started(duration: float)
signal reload_finished
## Emitted exactly once, on the frame the crystal closes and ammo becomes full.
signal ammo_refilled
signal fan_hammer_started
signal fan_hammer_finished
signal hit_landed(headshot: bool, killed: bool)
## An enemy crystal shield absorbed part or all of the hit (`broken` = shattered).
signal shield_hit(broken: bool)
## A shield or barrier cancelled the hit; listeners answer with a block cue and
## the world gets deflect sparks instead of ordinary crystal shards.
signal hit_blocked(point: Vector3, normal: Vector3)
## A target evaded the shot before damage applied.
signal hit_evaded(point: Vector3)
## Degrees of camera kick for this shot. `manual` is the fraction that stays.
signal recoil(pitch: float, yaw: float, manual: float)
## Directional camera roll kick (degrees, presentation only).
signal roll_kick(degrees: float)
## Camera shake for this shot, already scaled for aiming: peak degrees,
## FOV punch as a fraction of the current FOV, and its length in seconds. Pure
## presentation; the owner applies it to the view, never to where bullets go.
signal shake(degrees: float, fov_punch: float, duration: float)
signal hammers_changed(hammer_ids: Array[String])

const CRYSTAL_IMPACT := preload("res://weapons/effects/crystal_impact.gd")
const SNAP_FLASH_TIME := 0.06
const SHOOT_MASK := CollisionLayers.WORLD | CollisionLayers.HITBOXES
## Voices for gunshots. A shot rings on its own voice, so a burst cannot cut the
## tail of the one before it (assigning a new stream to a playing
## AudioStreamPlayer stops it).
const SHOT_VOICES := 8
const WEAPON_DRY_BUS := &"WeaponDry"
const WEAPON_TAIL_BUS := &"WeaponTail"
## Fixed seed for every random thing the player *sees or hears* from the gun
## (kick direction, pitch). Separate from the global generator, which belongs to
## the simulation (ADR 0005).
const FEEL_SEED := 0x6B1CC
## Per-shot playback variation: pitch and level, from the private feel generator.
const SHOT_PITCH_JITTER := 0.035
const SHOT_VOLUME_JITTER_DB := 0.75
## A burst overlaps several voices; from this count on the incoming shot is
## quieter, so rapid fire does not grow louder and harsher.
const SHOT_VOICE_DUCK_COUNT := 4
const SHOT_VOICE_DUCK_DB := -2.0
const BEAM_COLOR_COLD := Color(0.32, 0.82, 1.0, 0.85)
const BEAM_COLOR_HOT := Color(1.0, 0.24, 0.18, 0.95)
const COOLDOWN_EPSILON := 0.000001
const BARREL_CLUSTER_NODE := "BarrelCluster"
const MAX_BARREL_SPIN_RAD_S := 26.0
const BARREL_SPIN_CURVE_EXP := 1.35
const SPIN_AUDIO_THRESHOLD := 0.02
const SPIN_AUDIO_PITCH_MIN := 0.52
const SPIN_AUDIO_PITCH_MAX := 1.38
const SPIN_AUDIO_DB_MIN := -26.0
const SPIN_AUDIO_DB_MAX := -11.5

@export var data: WeaponData = preload("res://weapons/obsidian_pistol/obsidian_pistol.tres"):
	set(value):
		data = value
		aiming = aiming and can_ads()
		if not can_secondary_spin_up():
			_secondary_spin_active = false
			_secondary_spin_held_override = false
		if data == null or data.spin_up_time <= 0.0:
			_stop_spin_audio()
@export_range(WeaponCatalog.MIN_LEVEL, WeaponCatalog.MAX_LEVEL) var weapon_level := WeaponCatalog.MIN_LEVEL:
	set(value):
		weapon_level = clampi(value, WeaponCatalog.MIN_LEVEL, WeaponCatalog.MAX_LEVEL)
@export var stats: Stats
@export var camera: Camera3D
## Set by BoonManager.bind(); the tracer tint follows the equipped GUN core.
var boons: BoonManager
## The shooter's body, excluded from the ray. Its `team` filters friendly fire.
@export var shooter: CollisionObject3D

var ammo := 0
## Negative reserve means energy is regenerated, not taken from an ammo bag.
var reserve := -1
var aiming := false:
	set(value):
		aiming = value and can_ads()
var moving := false
var airborne := false
## Gameplay can disable the trigger while keeping presentation alive.
var trigger_enabled := true
var spin_progress := 0.0
var overheat_heat := 0.0
var beam_heat := 0.0
var beam_overheat_pressure := 0.0
var boon_hook: Callable
## Runtime Cognitive Reforge Hammer state (orthogonal to WeaponCatalog Lv1-5).
## Strategy hook signature: `(event: StringName, context: Dictionary) -> void`.
var active_hammers: Array[String] = []
var hammer_hook: Callable
var ballistic_hammers: BallisticHammerBehaviors
## Runtime M5-2 Weapon Aspect controller (orthogonal to Lv1-5 and M3 hammers).
var equipped_aspect_id: String = ""
var equipped_aspect_rank: int = WeaponAspectCatalog.MIN_RANK
var aspect_behaviors: WeaponAspectBehaviors

var _state: ActionState = ActionState.IDLE
var _cooldown := 0.0
var _spread := 0.0
var _reload_left := 0.0:
	set(value):
		_reload_left = maxf(value, 0.0)
		if _reload_left <= 0.0 and _state == ActionState.RELOADING:
			_state = ActionState.IDLE
var _reload_total := 0.85
var _reload_empty := false
var _reload_start_speed := 1.0
var _fan_shots_fired := 0
var _fan_spread := 0.0
var _overheat_left := 0.0
var _trigger_held_override := false
var _secondary_spin_held_override := false
var _secondary_spin_blocked := false
var _secondary_spin_active := false
var _auto_repeat_shot := false
var _beam_origin := Vector3.ZERO
const BEAM_HIT_LIGHT_RANGE := 3.8
const BEAM_HIT_SPARK_COUNT := 8

var _beam_end := Vector3.ZERO
var _beam_hit_normal := Vector3.UP
var _beam_hitting := false
var _beam_hit_collider: Object
var _beam_fx_left := 0.0
var _beam_ammo_accum := 0.0
var _beam_sway_time := 0.0
var _beam_spark_phase := 0.0
var _beam_visual: Node3D
var _beam_outer: MeshInstance3D
var _beam_core: MeshInstance3D
var _beam_arc: MeshInstance3D
var _beam_dark_sheath: MeshInstance3D
var _beam_hit_glow: MeshInstance3D
var _beam_hit_ring: MeshInstance3D
var _beam_hit_light: OmniLight3D
var _beam_hit_sparks_root: Node3D
var _beam_hit_sparks: Array[MeshInstance3D] = []
var _beam_outer_mat: ShaderMaterial
var _beam_core_mat: ShaderMaterial
var _beam_arc_mat: ShaderMaterial
var _beam_dark_sheath_mat: ShaderMaterial
var _beam_hit_mat: ShaderMaterial
var _beam_hit_ring_mat: ShaderMaterial
var _beam_hit_spark_mat: ShaderMaterial
var _beam_preset_ver := -1
var _melee_active := false
var _view: Node3D
var _muzzle: Node3D
var _muzzle_rig: MuzzleFlashRig
## Optional `Muzzle/Flash` node in the view scene, shown for one frame per shot.
var _flash: Node3D
var _flash_left := 0.0
var _barrel_cluster: Node3D
var _barrel_spin_speed := 0.0
var _barrel_spin_angle := 0.0
var _shot_voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _gunshot_variants: Array[AudioStreamWAV] = []
var _fan_variants: Array[AudioStreamWAV] = []
var _variant_seq := 0
var _fan_variant_seq := 0
## Reload and dry-fire clicks. Never shares a voice with a gunshot.
var _handling_voice: AudioStreamPlayer
## Low-ammo crystal tick. Its own voice, so it layers over a gunshot tail.
var _low_ammo_sound: AudioStreamWAV
var _low_ammo_voice: AudioStreamPlayer
## Continuous rotary motor loop & stop-fire brake for spin-up weapons.
var _spin_loop_sound: AudioStreamWAV
var _spindown_sound: AudioStreamWAV
var _spin_voice: AudioStreamPlayer
var _spindown_voice: AudioStreamPlayer
var _gatling_was_firing := false
var _gatling_chatter_time := 0.0
## Continuous 3-layer stereo laser audio (foundation on _shot_voices[0], plus
## dedicated shimmer air & pitch-climbing harmonic chord + ignition snap).
var _laser_ignite_sound: AudioStreamWAV
var _beam_shimmer_sound: AudioStreamWAV
var _beam_harm_sound: AudioStreamWAV
var _beam_shimmer_voice: AudioStreamPlayer
var _beam_harm_voice: AudioStreamPlayer
var _beam_audio_active := false
var _beam_lock_blend := 0.0
var _roll_parity := 1.0
var _spring := ViewSpring.new()
var _view_base := Vector3.ZERO
## Impacts of the current shot that still get the full debris / droplet effect,
## so effects have a bounded cost.
var _detail_left := 0
## Tracers this shot may still draw (`data.max_tracers`).
var _tracers_left := 0
const CRIT_SEED := 0x5C17B001
var _feel_rng := RandomNumberGenerator.new()
var _crit_rng := RandomNumberGenerator.new()
var _gunshot: AudioStreamWAV
var _reload_sound: AudioStreamWAV
var _dry_sound: AudioStreamWAV
var _overheat_vent_sound: AudioStreamWAV
var _shot_context: Dictionary = {}
var _cached_level_weapon_id := ""
var _cached_level_value := -1
var _cached_level_spec: WeaponCatalog.WeaponLevelSpec
var _runtime_special_muls: Dictionary = {}
var _energy_hammers: EnergyHammerBehaviors


func _ready() -> void:
	_reload_sound = ProceduralAudio.generate("hit_tink")
	_dry_sound = ProceduralAudio.generate("dry")
	_feel_rng.seed = FEEL_SEED
	_crit_rng.seed = CRIT_SEED
	var dry_bus: StringName = WEAPON_DRY_BUS if AudioServer.get_bus_index(WEAPON_DRY_BUS) >= 0 else &"Master"
	var tail_bus: StringName = WEAPON_TAIL_BUS if AudioServer.get_bus_index(WEAPON_TAIL_BUS) >= 0 else dry_bus
	_handling_voice = AudioStreamPlayer.new()
	_handling_voice.bus = dry_bus
	add_child(_handling_voice)
	_low_ammo_sound = ProceduralAudio.generate("pistol_low_ammo")
	_low_ammo_voice = AudioStreamPlayer.new()
	_low_ammo_voice.bus = dry_bus
	_low_ammo_voice.stream = _low_ammo_sound
	add_child(_low_ammo_voice)
	_spin_voice = AudioStreamPlayer.new()
	_spin_voice.bus = dry_bus
	add_child(_spin_voice)
	_spindown_voice = AudioStreamPlayer.new()
	_spindown_voice.bus = dry_bus
	add_child(_spindown_voice)
	_beam_shimmer_voice = AudioStreamPlayer.new()
	_beam_shimmer_voice.bus = tail_bus
	add_child(_beam_shimmer_voice)
	_beam_harm_voice = AudioStreamPlayer.new()
	_beam_harm_voice.bus = dry_bus
	add_child(_beam_harm_voice)
	for voice in SHOT_VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = dry_bus
		add_child(player)
		_shot_voices.append(player)
	if data == null:
		push_error("Weapon requires weapon data")
		return
	aiming = aiming and can_ads()
	var initial_view: Node3D = data.view_scene.instantiate() if data.view_scene != null else _placeholder_view()
	add_child(initial_view)
	ammo = magazine_capacity()
	reserve = data.reserve_ammo
	sync_audio_and_spring_for_data()
	_view_base = data.hip_position
	bind_view(initial_view)
	_view.position = _view_base
	ensure_ballistic_hammers()
	ensure_aspect_behaviors()
	if equipped_aspect_id.is_empty():
		set_aspect(WeaponAspectCatalog.default_aspect_for_weapon(data.weapon_id), WeaponAspectCatalog.MIN_RANK)
	else:
		set_aspect(equipped_aspect_id, equipped_aspect_rank)
	ammo_changed.emit(ammo, reserve)
	if stats != null:
		stats.changed.connect(func(): ammo_changed.emit(ammo, reserve))


func _exit_tree() -> void:
	if _energy_hammers != null:
		_energy_hammers.cleanup()
	_beam_hit_collider = null
	if is_instance_valid(_beam_hit_light):
		_beam_hit_light.light_energy = 0.0
		_beam_hit_light.visible = false
	if is_instance_valid(_beam_hit_sparks_root):
		_beam_hit_sparks_root.visible = false
	if is_instance_valid(_beam_visual):
		_beam_visual.visible = false
	for voice in _shot_voices:
		voice.stop()
		voice.stream = null
	if _handling_voice != null:
		_handling_voice.stop()
		_handling_voice.stream = null
	if _low_ammo_voice != null:
		_low_ammo_voice.stop()
		_low_ammo_voice.stream = null
	if _spin_voice != null:
		_spin_voice.stop()
		_spin_voice.stream = null
	if _spindown_voice != null:
		_spindown_voice.stop()
		_spindown_voice.stream = null
	if _beam_shimmer_voice != null:
		_beam_shimmer_voice.stop()
		_beam_shimmer_voice.stream = null
	if _beam_harm_voice != null:
		_beam_harm_voice.stop()
		_beam_harm_voice.stream = null


## Refreshes cached shot variants, beam/spin streams, and dual-spring parameters
## whenever `data` is initialized or swapped by `Player.equip_weapon`.
func sync_audio_and_spring_for_data() -> void:
	if data == null:
		return
	_stop_beam_audio()
	_gatling_was_firing = false
	_variant_seq = 0
	_fan_variant_seq = 0
	_gunshot = ProceduralAudio.generate(data.gunshot_sound)
	_gunshot_variants.clear()
	if not data.is_beam:
		_gunshot_variants.assign(ProceduralAudio.generate_variants(data.gunshot_sound, ProceduralAudio.SHOT_VARIANT_COUNT))
	_fan_variants.clear()
	if data.secondary_mode == WeaponData.SecondaryMode.FAN_HAMMER:
		_fan_variants.assign(ProceduralAudio.generate_variants("gun_pistol_fan", ProceduralAudio.SHOT_VARIANT_COUNT))
	if data.is_beam:
		_overheat_vent_sound = ProceduralAudio.generate("laser_overheat_vent")
		_laser_ignite_sound = ProceduralAudio.generate("laser_ignite")
		_beam_shimmer_sound = ProceduralAudio.generate("laser_loop_shimmer")
		_beam_harm_sound = ProceduralAudio.generate("laser_loop_harmonic")
	if data.spin_up_time > 0.0:
		_spin_loop_sound = ProceduralAudio.generate("gatling_spin_loop")
		_spindown_sound = ProceduralAudio.generate("gatling_spindown")
	_spring.stiffness = data.view_spring_stiffness
	_spring.damping = data.view_spring_damping
	_spring.rot_stiffness = data.view_rot_stiffness
	_spring.rot_damping = data.view_rot_damping


func can_ads() -> bool:
	if is_instance_valid(ballistic_hammers) and ballistic_hammers.blocks_ads():
		return false
	return data != null and data.secondary_mode == WeaponData.SecondaryMode.ADS


func can_secondary_spin_up() -> bool:
	return data != null and data.secondary_mode == WeaponData.SecondaryMode.SPIN_UP \
		and data.spin_up_time > 0.0


## World-space hand frame. A view may animate it during crystal reassembly.
func grip_transform() -> Transform3D:
	if is_instance_valid(_view) and _view.has_method("hand_frame"):
		return _view.hand_frame()
	return _view.global_transform if is_instance_valid(_view) else global_transform


func fov_for(base_fov: float) -> float:
	if can_ads() and aiming:
		return data.ads_fov
	if can_secondary_spin_up() and _secondary_spin_active \
			and not is_zero_approx(data.spin_brace_fov_delta) and spin_progress > 0.0:
		return base_fov + data.spin_brace_fov_delta * clampf(spin_progress, 0.0, 1.0)
	return base_fov


func set_weapon_level(level: int, refill_magazine := false) -> void:
	weapon_level = clampi(level, WeaponCatalog.MIN_LEVEL, WeaponCatalog.MAX_LEVEL)
	_runtime_special_muls.clear()
	if data == null:
		return
	if refill_magazine:
		ammo = magazine_capacity()
	else:
		ammo = mini(ammo, magazine_capacity())
	if is_inside_tree():
		ammo_changed.emit(ammo, reserve)


func set_runtime_special_multipliers(overrides: Dictionary) -> void:
	_runtime_special_muls.clear()
	for key in overrides:
		_runtime_special_muls[str(key)] = float(overrides[key])


## Installs active Cognitive Reforge Hammers for this weapon, filtering out
## invalid, duplicate, mutually exclusive, or cross-weapon IDs.
func set_active_hammers(ids: Array[String]) -> void:
	var weapon_id := data.weapon_id if data != null else ""
	var clean: Array[String] = []
	if not weapon_id.is_empty():
		clean = WeaponHammerCatalog.sanitize_for_weapon(weapon_id, ids)
	else:
		for hid in ids:
			if WeaponHammerCatalog.is_valid(hid) and not clean.has(hid) and clean.size() < WeaponHammerCatalog.MAX_HAMMERS_PER_RUN:
				var conflict := false
				for prev in clean:
					if WeaponHammerCatalog.are_mutually_exclusive(prev, hid):
						conflict = true
						break
				if not conflict:
					clean.append(hid)
	if active_hammers == clean:
		return
	active_hammers.assign(clean)
	ensure_ballistic_hammers().reset_state()
	_ensure_energy_hammers().on_hammers_changed()
	hammers_changed.emit(active_hammers.duplicate())


func ensure_ballistic_hammers() -> BallisticHammerBehaviors:
	if not is_instance_valid(ballistic_hammers):
		ballistic_hammers = BallisticHammerBehaviors.new()
		ballistic_hammers.name = "BallisticHammerBehaviors"
		add_child(ballistic_hammers)
		ballistic_hammers.bind(self)
	return ballistic_hammers


func get_active_hammers() -> Array[String]:
	return active_hammers.duplicate()


func has_hammer(id: String) -> bool:
	return active_hammers.has(id)


func clear_hammers() -> void:
	if active_hammers.is_empty():
		return
	active_hammers.clear()
	if is_instance_valid(ballistic_hammers):
		ballistic_hammers.reset_state()
	if _energy_hammers != null:
		_energy_hammers.on_hammers_changed()
	hammers_changed.emit(active_hammers.duplicate())


func _ensure_energy_hammers() -> EnergyHammerBehaviors:
	if _energy_hammers == null:
		_energy_hammers = EnergyHammerBehaviors.new(self)
	return _energy_hammers


func get_energy_hammers() -> EnergyHammerBehaviors:
	return _ensure_energy_hammers()


func try_vent_blast() -> bool:
	return _ensure_energy_hammers().try_vent_blast()


func ensure_aspect_behaviors() -> WeaponAspectBehaviors:
	if not is_instance_valid(aspect_behaviors):
		aspect_behaviors = WeaponAspectBehaviors.new()
		aspect_behaviors.name = "WeaponAspectBehaviors"
		add_child(aspect_behaviors)
		aspect_behaviors.bind(self)
	return aspect_behaviors


func set_aspect(aspect_id: String, rank: int = WeaponAspectCatalog.MIN_RANK) -> void:
	var wid := data.weapon_id if data != null else WeaponCatalog.DEFAULT_WEAPON_ID
	var resolved_id := aspect_id
	if not WeaponAspectCatalog.belongs_to_weapon(wid, resolved_id):
		resolved_id = WeaponAspectCatalog.default_aspect_for_weapon(wid)
	var resolved_rank := WeaponAspectCatalog.MIN_RANK if WeaponAspectCatalog.is_original(resolved_id) \
		else clampi(rank, WeaponAspectCatalog.MIN_RANK, WeaponAspectCatalog.MAX_RANK)
	equipped_aspect_id = resolved_id
	equipped_aspect_rank = resolved_rank
	set_meta(&"aspect_id", equipped_aspect_id)
	set_meta(&"aspect_rank", equipped_aspect_rank)
	var controller := ensure_aspect_behaviors()
	controller.set_aspect(equipped_aspect_id, equipped_aspect_rank)
	if is_instance_valid(_view):
		WeaponAspectVisuals.apply_to_view(_view, wid, equipped_aspect_id, equipped_aspect_rank)


func get_aspect_state() -> Dictionary:
	return aspect_behaviors.get_state_snapshot() if is_instance_valid(aspect_behaviors) else {}


func notify_ability_switched() -> void:
	if is_instance_valid(aspect_behaviors):
		aspect_behaviors.notify_ability_switched()


func try_aspect_pulse_cast(origin: Vector3 = Vector3.ZERO, direction: Vector3 = Vector3.ZERO) -> bool:
	if is_instance_valid(aspect_behaviors):
		return aspect_behaviors.try_standalone_pulse_cast(origin, direction)
	return false


func get_level_multipliers() -> Dictionary:
	if data == null:
		return {}
	return WeaponCatalog.level_multipliers(data.weapon_id, weapon_level)


func magazine_capacity() -> int:
	if data == null or data.magazine_size <= 0:
		return 0
	return ceili(data.magazine_size * _level_magazine_mul() * _stat(Stats.MAGAZINE_SIZE))


func is_reloading() -> bool:
	return _state == ActionState.RELOADING


func reload_progress() -> float:
	if not is_reloading():
		return 0.0
	return clampf(1.0 - _reload_left / maxf(_reload_total, 0.001), 0.0, 1.0)


func is_fan_hammering() -> bool:
	return _state == ActionState.FAN_HAMMER


func get_spin_progress() -> float:
	return spin_progress


func get_barrel_spin_speed() -> float:
	return _barrel_spin_speed


func get_barrel_spin_angle() -> float:
	return _barrel_spin_angle


func get_barrel_cluster() -> Node3D:
	return _barrel_cluster if is_instance_valid(_barrel_cluster) else null


func bind_view(new_view: Node3D) -> void:
	_view = new_view
	_barrel_spin_speed = 0.0
	_barrel_spin_angle = 0.0
	_secondary_spin_active = false
	_gatling_was_firing = false
	_stop_spin_audio()
	_stop_spindown_audio()
	_stop_beam_audio()
	if data != null and data.spin_up_time > 0.0 and _spin_loop_sound == null:
		_spin_loop_sound = ProceduralAudio.generate("gatling_spin_loop")
	if not is_instance_valid(_view):
		_muzzle = null
		_muzzle_rig = null
		_flash = null
		_barrel_cluster = null
		return
	_muzzle = _view.get_node_or_null("Muzzle") as Node3D
	_flash = _view.get_node_or_null("Muzzle/Flash") as Node3D
	if _flash != null:
		_flash.visible = false
		# Keep _flash node state machine intact for legacy tests, while hiding legacy flat prism mesh
		if _flash is MeshInstance3D:
			(_flash as MeshInstance3D).mesh = null
		for fc in _flash.get_children():
			if fc is MeshInstance3D:
				(fc as MeshInstance3D).visible = false
	_muzzle_rig = null
	if _muzzle != null:
		var existing_rig := _muzzle.get_node_or_null("MuzzleFlashRig") as MuzzleFlashRig
		if existing_rig != null:
			_muzzle_rig = existing_rig
		else:
			_muzzle_rig = MuzzleFlashRig.new()
			_muzzle_rig.name = "MuzzleFlashRig"
			_muzzle.add_child(_muzzle_rig)
		var wid := data.weapon_id if data != null else "obsidian_pistol"
		_muzzle_rig.configure(wid)
	_barrel_cluster = _view.find_child(BARREL_CLUSTER_NODE, true, false) as Node3D


func is_spun_up() -> bool:
	if _energy_hammers != null and _energy_hammers.has_maglev_spin():
		return true
	return data == null or data.spin_up_time <= 0.0 or spin_progress >= 1.0 - 0.0001


func is_spinning() -> bool:
	return data != null and data.spin_up_time > 0.0 and spin_progress > 0.0001


func is_overheated() -> bool:
	return _state == ActionState.OVERHEATED


func get_overheat_cooldown_fraction() -> float:
	if not is_overheated() or data == null:
		return 0.0
	var total := (data.beam_overheat_cooldown_time if data.beam_overheat_cooldown_time > 0.0 else 1.6) \
		if data.is_beam else data.overheat_cooldown_time
	if total <= 0.0:
		return clampf(beam_heat if data.is_beam else overheat_heat, 0.0, 1.0)
	return clampf(_overheat_left / total, 0.0, 1.0)


func set_trigger_held(held: bool) -> void:
	_trigger_held_override = held


func set_secondary_spin_held(held: bool) -> void:
	_secondary_spin_held_override = held


func set_secondary_spin_blocked(blocked: bool) -> void:
	_secondary_spin_blocked = blocked


func is_secondary_spinning() -> bool:
	return _secondary_spin_active


func is_spin_audio_playing() -> bool:
	return _spin_voice != null and _spin_voice.playing


func get_move_speed_scale() -> float:
	var scale := 1.0
	if can_ads() and aiming:
		scale *= data.ads_move_scale
	if data != null and data.spin_up_time > 0.0 and spin_progress > 0.0:
		var effective_spin_move := _energy_hammers.gatling_move_speed_scale(data.spin_move_scale) if _energy_hammers != null else data.spin_move_scale
		scale *= lerpf(1.0, effective_spin_move, spin_progress)
	return scale


func is_beam_active() -> bool:
	return _state == ActionState.BEAMING


func get_beam_origin() -> Vector3:
	return _beam_origin


func get_beam_end() -> Vector3:
	return _beam_end


func is_beam_hitting() -> bool:
	return _beam_hitting


func get_beam_hit_collider() -> Object:
	return _beam_hit_collider if is_instance_valid(_beam_hit_collider) else null


func get_beam_heat() -> float:
	return beam_heat


func get_beam_overheat_pressure() -> float:
	return beam_overheat_pressure


func get_beam_damage_scale() -> float:
	if data == null:
		return 1.0
	return lerpf(1.0, maxf(data.beam_max_damage_scale, 1.0), beam_heat)


func get_beam_visual() -> Node3D:
	return _beam_visual


func spread_degrees() -> float:
	var total := _base_spread_degrees()
	if is_fan_hammering():
		total += _fan_spread
	if not active_hammers.is_empty():
		var spread_ctx := {"weapon": self, "spread": total}
		_hammer(&"query_spread", spread_ctx)
		total = maxf(float(spread_ctx.get("spread", total)), 0.0)
	if _energy_hammers != null:
		total *= _energy_hammers.gatling_spread_multiplier()
	if data != null and data.is_beam and data.beam_high_heat_sway_degrees > 0.0 and beam_heat > 0.70:
		total += data.beam_high_heat_sway_degrees * clampf((beam_heat - 0.70) / 0.30, 0.0, 1.0)
	return total


func _base_spread_degrees() -> float:
	var total := (data.ads_spread if can_ads() and aiming else data.hip_spread) + _spread
	if can_secondary_spin_up() and _secondary_spin_active and spin_progress > 0.0 \
			and not is_equal_approx(data.spin_brace_spread_scale, 1.0):
		total *= lerpf(1.0, data.spin_brace_spread_scale, clampf(spin_progress, 0.0, 1.0))
	if airborne:
		total *= data.airborne_spread_scale
	elif moving:
		total *= data.move_spread_scale
	if data.pellets > 1:
		total *= _level_special_mul("pellet_spread_mul")
	return total


func _process(delta: float) -> void:
	if get_tree().paused or data == null:
		_stop_spin_audio()
		return
	_step_combat_process(delta)
	_step_barrel_spin(delta)


func _step_combat_process(delta: float) -> void:
	if is_instance_valid(aspect_behaviors):
		aspect_behaviors.step_aspect(delta)
	if _energy_hammers != null:
		_energy_hammers.step_frame(delta)
	if is_fan_hammering():
		_cooldown -= delta
	else:
		_cooldown = maxf(_cooldown - delta, 0.0)
	if _flash != null and _flash_left > 0.0:
		_flash_left -= delta
		_flash.visible = _flash_left > 0.0
	_spread = move_toward(_spread, 0.0, data.spread_recovery * delta)
	var target := data.ads_position if can_ads() and aiming else data.hip_position
	if can_secondary_spin_up() and _secondary_spin_active and spin_progress > 0.0 \
			and data.spin_brace_offset != Vector3.ZERO:
		target += data.spin_brace_offset * clampf(spin_progress, 0.0, 1.0)
	if _melee_active:
		target += Vector3(0.07, -0.015, 0.015)
	_view_base = _view_base.lerp(target, minf(14.0 * delta, 1.0))
	_apply_view_pose(delta)

	if _state == ActionState.OVERHEATED:
		_step_overheat_lockout(delta)
		_sync_view_thermal_state()

	if not active_hammers.is_empty():
		_hammer(&"process", {"weapon": self, "delta": delta})

	if is_reloading():
		_secondary_spin_active = false
		_step_spin_down(delta)
		_cool_beam(delta)
		_cool_overheat(delta)
		_reload_left = maxf(_reload_left - delta * _stat(Stats.RELOAD_SPEED) / _reload_start_speed, 0.0)
		_update_reassembly(1.0 - _reload_left / maxf(_reload_total, 0.001))
		if _reload_left <= COOLDOWN_EPSILON:
			_finish_reload()
		_sync_view_thermal_state()
		return

	if is_fan_hammering():
		if not trigger_enabled or ammo <= 0:
			_end_fan_hammer()
			_cooldown = maxf(_cooldown, 0.0)
			return
		while is_fan_hammering() and _cooldown <= COOLDOWN_EPSILON and ammo > 0:
			_fire_fan_shot()
		if not is_fan_hammering():
			_cooldown = maxf(_cooldown, 0.0)
		return

	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if Input.is_action_just_pressed("reload"):
		try_reload()
		if is_reloading():
			_step_spin_down(delta)
			_cool_beam(delta)
			_sync_view_thermal_state()
			return

	if _state == ActionState.IDLE and trigger_enabled and not active_hammers.is_empty():
		var sec_ctx := {
			"weapon": self,
			"delta": delta,
			"captured": captured,
			"aim_pressed": captured and Input.is_action_pressed("aim"),
			"aim_just_pressed": captured and Input.is_action_just_pressed("aim"),
			"handled": false,
		}
		_hammer(&"secondary_input", sec_ctx)
		if bool(sec_ctx.get("handled", false)) and (is_reloading() or is_fan_hammering() or _cooldown > COOLDOWN_EPSILON):
			return

	if _state == ActionState.IDLE and captured and trigger_enabled \
			and data.secondary_mode == WeaponData.SecondaryMode.FAN_HAMMER \
			and not (is_instance_valid(ballistic_hammers) and ballistic_hammers.blocks_fan_hammer()) \
			and Input.is_action_just_pressed("aim"):
		if try_fan_hammer():
			return

	if captured and trigger_enabled and Input.is_action_just_pressed("aim") \
			and _energy_hammers != null and _energy_hammers.try_vent_blast():
		return

	var fire_held := _trigger_held_override or (captured and Input.is_action_pressed("fire"))
	var secondary_spin_held := can_secondary_spin_up() and not _secondary_spin_blocked \
		and (_secondary_spin_held_override or (captured and Input.is_action_pressed("aim")))

	if data.is_beam:
		_step_spin_down(delta)
		if _energy_hammers != null and _energy_hammers.is_pulse_cannon_mode():
			_stop_beam()
			if not is_overheated():
				_cool_beam(delta)
			var can_charge := fire_held and trigger_enabled and not is_overheated() and camera != null \
				and (data.magazine_size <= 0 or ammo > 0)
			_energy_hammers.step_pulse_cannon(delta, can_charge)
			if fire_held and trigger_enabled and not is_overheated() and data.magazine_size > 0 and ammo <= 0:
				if reserve != 0:
					try_reload()
				elif captured and Input.is_action_just_pressed("fire"):
					_play_handling(_dry_sound, -4.0)
			_sync_view_thermal_state()
			return
		if fire_held and trigger_enabled and not is_overheated() and camera != null \
				and (data.magazine_size <= 0 or ammo > 0):
			_step_beam(delta)
		else:
			_stop_beam()
			if not is_overheated():
				_cool_beam(delta)
			if fire_held and trigger_enabled and not is_overheated() and data.magazine_size > 0 and ammo <= 0:
				if reserve != 0:
					try_reload()
				elif captured and Input.is_action_just_pressed("fire"):
					_play_handling(_dry_sound, -4.0)
		_sync_view_thermal_state()
		return

	_cool_beam(delta)

	if data.spin_up_time > 0.0:
		var can_spin := trigger_enabled and not is_overheated()
		if fire_held and can_spin and ammo <= 0:
			_secondary_spin_active = false
			if _state == ActionState.SPINNING_UP:
				_state = ActionState.IDLE
			_step_spin_down(delta)
			_cool_overheat(delta)
			if reserve != 0:
				try_reload()
			elif captured and Input.is_action_just_pressed("fire"):
				_play_handling(_dry_sound, -4.0)
			_sync_view_thermal_state()
			return
		var wants_fire := fire_held and can_spin and ammo > 0
		var wants_pre_spin := secondary_spin_held and can_spin
		var spin_demanded := wants_fire or wants_pre_spin
		_secondary_spin_active = wants_pre_spin
		if spin_demanded:
			if _energy_hammers != null and _energy_hammers.has_maglev_spin():
				spin_progress = 1.0
			else:
				var effective_spin_up := maxf(data.spin_up_time * _level_special_mul("spin_up_mul"), 0.001)
				spin_progress = minf(spin_progress + delta / effective_spin_up, 1.0)
			if wants_fire and is_spun_up():
				if _state == ActionState.SPINNING_UP:
					_state = ActionState.IDLE
				try_fire()
				if is_reloading() or is_overheated():
					_secondary_spin_active = false
			else:
				_state = ActionState.SPINNING_UP
				_cool_overheat(delta)
		else:
			if _state == ActionState.SPINNING_UP:
				_state = ActionState.IDLE
			_step_spin_down(delta)
			if not is_overheated():
				_cool_overheat(delta)
		_sync_view_thermal_state()
		return
	_secondary_spin_active = false

	if not is_overheated() and not fire_held:
		_cool_overheat(delta)

	var trigger := fire_held if data.fire_mode == WeaponData.FireMode.AUTO \
		else (captured and Input.is_action_just_pressed("fire"))
	if trigger and trigger_enabled:
		_auto_repeat_shot = data.fire_mode == WeaponData.FireMode.AUTO and not (captured and Input.is_action_just_pressed("fire"))
		try_fire()
		_auto_repeat_shot = false
	_sync_view_thermal_state()


## ADS / hip position, plus whatever the shot spring and high-RPM chatter are doing.
func _apply_view_pose(delta: float) -> void:
	_spring.step(delta)
	if not is_instance_valid(_view):
		return
	var jitter_pos := Vector3.ZERO
	var jitter_rot := Vector3.ZERO
	if data != null and data.spin_up_time > 0.0 and spin_progress > 0.05:
		_gatling_chatter_time += delta
		var fire_amp := 1.0 if _gatling_was_firing else 0.30
		var sp := clampf(spin_progress, 0.0, 1.0) * fire_amp
		jitter_pos.z = sin(_gatling_chatter_time * 185.0) * 0.0028 * sp
		jitter_pos.x = cos(_gatling_chatter_time * 142.0) * 0.0014 * sp
		jitter_rot.z = sin(_gatling_chatter_time * 165.0) * 0.55 * sp
	elif data != null and data.is_beam and is_beam_active():
		_gatling_chatter_time += delta
		var heat_j := 0.25 + 0.75 * beam_heat + 0.5 * beam_overheat_pressure
		jitter_pos.x = sin(_gatling_chatter_time * 130.0) * 0.0010 * heat_j
		jitter_pos.y = cos(_gatling_chatter_time * 157.0) * 0.0010 * heat_j
		jitter_rot.z = sin(_gatling_chatter_time * 118.0) * 0.40 * heat_j
	_view.position = _view_base + _spring.position + jitter_pos
	_view.rotation = Vector3(
		deg_to_rad(_spring.rotation.x + jitter_rot.x),
		deg_to_rad(_spring.rotation.y + jitter_rot.y),
		deg_to_rad(_spring.rotation.z + jitter_rot.z)
	)


func _step_barrel_spin(delta: float) -> void:
	if data == null or data.spin_up_time <= 0.0 or spin_progress <= 0.0001:
		_barrel_spin_speed = 0.0
		_stop_spin_audio()
		if is_instance_valid(_view) and _view.has_method("set_barrel_spin"):
			_view.set_barrel_spin(0.0, 0.0, _barrel_spin_angle)
		return
	var clamped_spin := clampf(spin_progress, 0.0, 1.0)
	_barrel_spin_speed = MAX_BARREL_SPIN_RAD_S * pow(clamped_spin, BARREL_SPIN_CURVE_EXP)
	_barrel_spin_angle += _barrel_spin_speed * delta
	if is_instance_valid(_barrel_cluster):
		_barrel_cluster.rotation.z = wrapf(_barrel_spin_angle, 0.0, TAU)
	if is_instance_valid(_view) and _view.has_method("set_barrel_spin"):
		_view.set_barrel_spin(clamped_spin, _barrel_spin_speed, _barrel_spin_angle)
	_update_spin_audio(clamped_spin)


func _update_spin_audio(clamped_spin: float) -> void:
	if _spin_voice == null or not is_inside_tree():
		return
	if clamped_spin <= SPIN_AUDIO_THRESHOLD:
		_stop_spin_audio()
		return
	if _spin_loop_sound == null:
		_spin_loop_sound = ProceduralAudio.generate("gatling_spin_loop")
	if _spin_voice.stream != _spin_loop_sound:
		_spin_voice.stream = _spin_loop_sound
	_spin_voice.pitch_scale = lerpf(SPIN_AUDIO_PITCH_MIN, SPIN_AUDIO_PITCH_MAX, pow(clamped_spin, 0.85))
	_spin_voice.volume_db = lerpf(SPIN_AUDIO_DB_MIN, SPIN_AUDIO_DB_MAX, clamped_spin)
	if not _spin_voice.playing:
		_spin_voice.play()


func _stop_spin_audio() -> void:
	if _spin_voice != null and _spin_voice.playing:
		_spin_voice.stop()


func _stop_spindown_audio() -> void:
	if _spindown_voice != null and _spindown_voice.playing:
		_spindown_voice.stop()


func _play_gatling_spindown() -> void:
	if _spindown_voice == null or not is_inside_tree():
		return
	if _spindown_sound == null:
		_spindown_sound = ProceduralAudio.generate("gatling_spindown")
	_spindown_voice.stream = _spindown_sound
	_spindown_voice.pitch_scale = lerpf(0.86, 1.08, clampf(spin_progress, 0.0, 1.0))
	_spindown_voice.volume_db = -4.5
	_spindown_voice.play()


func _update_beam_audio(delta: float, hitting_enemy: bool) -> void:
	if not is_inside_tree() or _shot_voices.is_empty():
		return
	var lock_target := 1.0 if hitting_enemy else 0.0
	_beam_lock_blend = move_toward(_beam_lock_blend, lock_target, delta * (6.0 if hitting_enemy else 3.5))
	var base_voice := _shot_voices[0]
	if not _beam_audio_active:
		_beam_audio_active = true
		if _laser_ignite_sound == null:
			_laser_ignite_sound = ProceduralAudio.generate("laser_ignite")
		_play_handling(_laser_ignite_sound, -3.5)
		if base_voice.stream != _gunshot:
			base_voice.stream = _gunshot
		base_voice.play()
		if _beam_shimmer_voice != null:
			if _beam_shimmer_sound == null:
				_beam_shimmer_sound = ProceduralAudio.generate("laser_loop_shimmer")
			_beam_shimmer_voice.stream = _beam_shimmer_sound
			_beam_shimmer_voice.play()
		if _beam_harm_voice != null:
			if _beam_harm_sound == null:
				_beam_harm_sound = ProceduralAudio.generate("laser_loop_harmonic")
			_beam_harm_voice.stream = _beam_harm_sound
			_beam_harm_voice.play()
	var ramp := clampf(beam_heat, 0.0, 1.0)
	var stress := clampf(beam_overheat_pressure, 0.0, 1.0)
	var intensity := clampf(ramp * 0.72 + _beam_lock_blend * 0.20 + stress * 0.25, 0.0, 1.15)
	if not base_voice.playing:
		base_voice.stream = _gunshot
		base_voice.play()
	base_voice.pitch_scale = lerpf(0.94, 1.14, ramp) + 0.05 * stress
	base_voice.volume_db = lerpf(-9.5, -4.0, ramp)
	if _beam_shimmer_voice != null:
		if not _beam_shimmer_voice.playing:
			_beam_shimmer_voice.play()
		_beam_shimmer_voice.pitch_scale = lerpf(0.92, 1.32, ramp) + 0.12 * stress
		_beam_shimmer_voice.volume_db = lerpf(-11.5, -4.0, ramp) + 2.0 * _beam_lock_blend
	if _beam_harm_voice != null:
		if not _beam_harm_voice.playing:
			_beam_harm_voice.play()
		# Strong Symmetra-inspired harmonic climb (+10 semitones across full ramp + lock).
		_beam_harm_voice.pitch_scale = lerpf(0.85, 1.54, clampf(intensity, 0.0, 1.0))
		_beam_harm_voice.volume_db = lerpf(-15.0, -3.5, clampf(intensity, 0.0, 1.0))


func _stop_beam_audio() -> void:
	_beam_audio_active = false
	_beam_lock_blend = 0.0
	if _beam_shimmer_voice != null and _beam_shimmer_voice.playing:
		_beam_shimmer_voice.stop()
	if _beam_harm_voice != null and _beam_harm_voice.playing:
		_beam_harm_voice.stop()
	if not _shot_voices.is_empty() and _shot_voices[0].playing and _shot_voices[0].stream == _gunshot \
			and data != null and data.is_beam:
		_shot_voices[0].stop()


## Quick blade attacks keep the pistol in hand and only make room to the right.
func set_melee_active(active: bool) -> void:
	_melee_active = active
	if active:
		notify_ability_switched()


## Death/teardown cancels active states without granting ammo or snap signals.
func deactivate() -> void:
	trigger_enabled = false
	_trigger_held_override = false
	_secondary_spin_held_override = false
	_secondary_spin_blocked = false
	_secondary_spin_active = false
	_gatling_was_firing = false
	_stop_spin_audio()
	_stop_spindown_audio()
	_stop_beam_audio()
	if is_fan_hammering():
		_end_fan_hammer()
	if not active_hammers.is_empty():
		_hammer(&"deactivate", {"weapon": self})
	_stop_beam()
	if _energy_hammers != null:
		_energy_hammers.deactivate()
	_state = ActionState.IDLE
	_reload_left = 0.0
	_overheat_left = 0.0
	spin_progress = 0.0
	overheat_heat = 0.0
	beam_heat = 0.0
	beam_overheat_pressure = 0.0
	_barrel_spin_speed = 0.0
	_beam_ammo_accum = 0.0
	_beam_sway_time = 0.0
	_melee_active = false
	_update_reassembly(1.0)
	_sync_view_thermal_state()
	if is_instance_valid(_view) and _view.has_method("reset_fire_feedback"):
		_view.reset_fire_feedback()
	_spring.reset()
	if is_instance_valid(_flash):
		_flash.hide()
	if is_instance_valid(_muzzle_rig):
		_muzzle_rig.reset_immediate()
	for voice in _shot_voices:
		voice.stop()
	if _low_ammo_voice != null:
		_low_ammo_voice.stop()
	if _handling_voice != null:
		_handling_voice.stop()
	set_process(false)


func _update_reassembly(progress: float) -> void:
	if is_instance_valid(_view) and _view.has_method("set_reassembly_progress"):
		_view.set_reassembly_progress(progress)


func _boon(event: StringName, context: Dictionary) -> void:
	if boon_hook.is_valid():
		boon_hook.call(event, context)


func _hammer(event: StringName, context: Dictionary) -> void:
	if active_hammers.is_empty():
		return
	if is_instance_valid(ballistic_hammers):
		ballistic_hammers.on_event(event, context)
	if hammer_hook.is_valid():
		hammer_hook.call(event, context)


func _aspect(event: StringName, context: Dictionary) -> void:
	if is_instance_valid(aspect_behaviors):
		aspect_behaviors.on_event(event, context)


func try_fire() -> bool:
	if get_tree().paused or data == null or camera == null or not trigger_enabled \
			or _cooldown > COOLDOWN_EPSILON or is_reloading() or is_fan_hammering() \
			or is_overheated() or data.is_beam or not is_spun_up():
		return false
	if ammo <= 0:
		if reserve != 0:
			try_reload()
		elif Input.is_action_just_pressed("fire"):
			_play_handling(_dry_sound, -4.0)
		return false

	_shot_context = {
		"weapon": self,
		"source": shooter,
		"origin": camera.global_position,
		"direction": -camera.global_basis.z,
		"damage_multiplier": 1.0,
		"proc_depth": 0,
		"tag": &"gun",
		"manual_tap": not _auto_repeat_shot,
	}
	_boon(&"shoot_before", _shot_context)
	_hammer(&"fire_before", _shot_context)
	_aspect(&"fire_before", _shot_context)
	var ammo_cost := maxi(int(_shot_context.get("ammo_cost", 1)), 0)
	ammo = maxi(ammo - ammo_cost, 0)
	var cd_override := float(_shot_context.get("cooldown_override", -1.0))
	_cooldown = cd_override if cd_override >= 0.0 else data.fire_interval / _effective_fire_rate()
	var spread := float(_shot_context.get("spread_override", spread_degrees()))
	_detail_left = 3
	var tracers_override := int(_shot_context.get("tracers_override", -1))
	_tracers_left = tracers_override if tracers_override >= 0 else data.max_tracers
	var explicit_dirs: Array = _shot_context.get("pellet_directions", [])
	var pellet_count := maxi(int(_shot_context.get("pellets_override", data.pellets)), 1)
	if _shot_context.get("cancel_primary", false):
		# Projectile replacements resolve on shoot_fired, after spread and recoil advance.
		# Preserve hammer patterns and sample stock scatter at the original aim.
		if explicit_dirs.is_empty() and pellet_count > 1:
			for pellet in pellet_count:
				explicit_dirs.append(_spread_direction(_shot_context.direction, spread))
			_shot_context["pellet_directions"] = explicit_dirs
	elif not (_energy_hammers != null and _energy_hammers.handle_gatling_primary_override(_shot_context, spread)):
		if not explicit_dirs.is_empty():
			for dir in explicit_dirs:
				_shoot_ray(_shot_context.origin, (dir as Vector3).normalized())
		else:
			for pellet in pellet_count:
				_shoot_ray(_shot_context.origin, _spread_direction(_shot_context.direction, spread))
	var spread_add_scale := float(_shot_context.get("spread_add_scale", 1.0))
	_spread = minf(_spread + data.spread_per_shot * spread_add_scale, data.max_spread)

	_play_shot_variant(_gunshot_variants, _gunshot)
	_play_low_ammo_if_needed()
	if data.spin_up_time > 0.0:
		_gatling_was_firing = true
		_stop_spindown_audio()
	if _flash != null:
		_flash.rotation.z = _feel_rng.randf() * TAU
		_flash.visible = true
		_flash_left = 0.04
	_trigger_muzzle_rig()
	var recoil_scale := float(_shot_context.get("recoil_scale", 1.0))
	if recoil_scale > 0.0:
		_kick_view(recoil_scale)
		if is_instance_valid(_view) and _view.has_method("kick_fire"):
			_view.kick_fire()
		recoil.emit(data.camera_kick * recoil_scale,
			_feel_rng.randf_range(-data.camera_yaw, data.camera_yaw) * recoil_scale, data.recoil_manual)
	elif is_instance_valid(_view) and _view.has_method("kick_fire"):
		_view.kick_fire()
	fired.emit()
	_boon(&"shoot_fired", _shot_context)
	_hammer(&"fire_after", _shot_context)
	_aspect(&"fire_after", _shot_context)
	if _energy_hammers != null:
		_energy_hammers.on_gatling_shot_fired()
	Events.gunshot.emit(global_position)
	ammo_changed.emit(ammo, reserve)
	if data.overheat_per_shot > 0.0:
		overheat_heat = minf(overheat_heat + data.overheat_per_shot, 1.0)
		if hammer_hook.is_valid() and not active_hammers.is_empty():
			_hammer(&"overheat_changed", {"weapon": self, "heat": overheat_heat, "overheated": overheat_heat >= 1.0 - 0.0001})
		if overheat_heat >= 1.0 - 0.0001 and not (_energy_hammers != null and _energy_hammers.blocks_overheat_lockout()):
			_state = ActionState.OVERHEATED
			_overheat_left = data.overheat_cooldown_time
	if ammo == 0 and reserve != 0 and not is_overheated():
		try_reload(true)
	return true


func try_fan_hammer() -> bool:
	if get_tree().paused or data == null or camera == null or not trigger_enabled \
			or data.secondary_mode != WeaponData.SecondaryMode.FAN_HAMMER \
			or (is_instance_valid(ballistic_hammers) and ballistic_hammers.blocks_fan_hammer()) \
			or _state != ActionState.IDLE \
			or _cooldown > COOLDOWN_EPSILON:
		return false
	if ammo <= 0:
		if reserve != 0:
			try_reload()
		elif Input.is_action_just_pressed("aim"):
			_play_handling(_dry_sound, -4.0)
		return false
	_state = ActionState.FAN_HAMMER
	_fan_shots_fired = 0
	_fan_spread = 0.0
	if hammer_hook.is_valid() and not active_hammers.is_empty():
		_hammer(&"fan_hammer_started", {"weapon": self, "source": shooter})
	fan_hammer_started.emit()
	_fire_fan_shot()
	return true


func _fire_fan_shot() -> void:
	if data == null or camera == null or ammo <= 0:
		_end_fan_hammer()
		return
	_shot_context = {
		"weapon": self,
		"source": shooter,
		"origin": camera.global_position,
		"direction": -camera.global_basis.z,
		"damage_multiplier": data.fan_damage_scale,
		"proc_depth": 0,
		"tag": &"gun",
		"fan_hammer": true,
	}
	_boon(&"shoot_before", _shot_context)
	_hammer(&"fan_shot_before", _shot_context)
	_aspect(&"fan_shot_before", _shot_context)
	ammo -= 1
	var cd_override := float(_shot_context.get("cooldown_override", -1.0))
	var interval := cd_override if cd_override > 0.0 else maxf(data.fan_fire_interval / _effective_fire_rate(), 0.01)
	_cooldown = (_cooldown + interval) if _fan_shots_fired > 0 else interval
	var spread := float(_shot_context.get("spread_override", spread_degrees()))
	_detail_left = 3
	_tracers_left = data.max_tracers
	if not _shot_context.get("cancel_primary", false):
		if not (_energy_hammers != null and _energy_hammers.handle_gatling_primary_override(_shot_context, spread)):
			for pellet in maxi(data.pellets, 1):
				_shoot_ray(_shot_context.origin, _spread_direction(_shot_context.direction, spread))
	var fan_spread_mul := _level_special_mul("fan_spread_mul")
	_fan_spread = minf(
		_fan_spread + data.fan_spread_per_shot * fan_spread_mul,
		data.fan_max_spread * fan_spread_mul
	)

	_play_fan_shot_variant()
	_play_low_ammo_if_needed()
	if _flash != null:
		_flash.rotation.z = _feel_rng.randf() * TAU
		_flash.visible = true
		_flash_left = 0.04
	_trigger_muzzle_rig()
	_kick_view(1.15)
	if is_instance_valid(_view) and _view.has_method("kick_fire"):
		_view.kick_fire()
	var pitch := data.fan_camera_kick * (1.0 + 0.12 * float(_fan_shots_fired))
	var yaw := _feel_rng.randf_range(-data.camera_yaw * 1.35, data.camera_yaw * 1.35)
	recoil.emit(pitch, yaw, data.recoil_manual)
	fired.emit()
	_boon(&"shoot_fired", _shot_context)
	_hammer(&"fan_shot_after", _shot_context)
	Events.gunshot.emit(global_position)
	ammo_changed.emit(ammo, reserve)
	_fan_shots_fired += 1
	if ammo <= 0:
		_end_fan_hammer()
		if reserve != 0:
			try_reload(true)


func _end_fan_hammer() -> void:
	if _state != ActionState.FAN_HAMMER:
		return
	_state = ActionState.IDLE
	_fan_spread = 0.0
	fan_hammer_finished.emit()


func try_reload(keep_muzzle_light := false) -> void:
	if get_tree().paused or data == null or not trigger_enabled \
			or is_reloading() or is_fan_hammering() or is_overheated() \
			or reserve == 0 or data.magazine_size <= 0 or ammo >= magazine_capacity():
		return
	_stop_beam()
	_beam_ammo_accum = 0.0
	beam_overheat_pressure = 0.0
	_state = ActionState.RELOADING
	_reload_empty = ammo == 0
	_reload_start_speed = maxf(_stat(Stats.RELOAD_SPEED), 0.001)
	_reload_total = _reload_duration(_reload_empty)
	_reload_left = _reload_total
	_update_reassembly(0.0)
	if is_instance_valid(_view) and _view.has_method("reset_fire_feedback"):
		_view.reset_fire_feedback(keep_muzzle_light)
	reload_started.emit(_reload_left)
	var reload_ctx := {"source": shooter, "weapon": self, "empty": _reload_empty, "ammo": ammo}
	_boon(&"reload_started", reload_ctx)
	_hammer(&"reload_started", reload_ctx)


func _finish_reload() -> void:
	_reload_left = 0.0
	_state = ActionState.IDLE
	_update_reassembly(1.0)
	var taken := magazine_capacity() - ammo
	if reserve >= 0:
		taken = mini(taken, reserve)
		reserve -= taken
	ammo += taken
	_play_handling(_reload_sound, -4.0)
	if _flash != null:
		_flash.visible = true
		_flash_left = SNAP_FLASH_TIME
	if is_instance_valid(_muzzle_rig):
		_muzzle_rig.trigger_shot(data.weapon_id if data != null else "obsidian_pistol", 0.0)
	ammo_refilled.emit()
	reload_finished.emit()
	var reload_done_ctx := {"source": shooter, "weapon": self, "empty": _reload_empty, "ammo": ammo}
	_boon(&"reload_finished", reload_done_ctx)
	_hammer(&"reload_finished", reload_done_ctx)
	_aspect(&"reload_finished", reload_done_ctx)
	ammo_changed.emit(ammo, reserve)


## Refills a fraction of magazine capacity without waiting for reload animation.
func refill_magazine_fraction(fraction: float) -> int:
	if data == null or fraction <= 0.0:
		return 0
	var cap := magazine_capacity()
	if cap <= 0 or ammo >= cap:
		return 0
	var want := maxi(1, ceili(float(cap) * fraction))
	var add := mini(want, cap - ammo)
	if reserve >= 0:
		add = mini(add, reserve)
		reserve -= add
	if add <= 0:
		return 0
	ammo += add
	if _state == ActionState.RELOADING and ammo >= cap:
		_reload_left = 0.0
		_state = ActionState.IDLE
		_update_reassembly(1.0)
	ammo_changed.emit(ammo, reserve)
	return add


func _reload_duration(empty: bool) -> float:
	var base_time := data.reload_time_empty if empty else data.reload_time_tactical
	return base_time / _stat(Stats.RELOAD_SPEED)


func _step_spin_down(delta: float) -> void:
	if _gatling_was_firing and spin_progress > 0.30:
		_gatling_was_firing = false
		_play_gatling_spindown()
	elif _gatling_was_firing:
		_gatling_was_firing = false
	if spin_progress <= 0.0 or data == null:
		return
	var down_time := data.spin_down_time if data.spin_down_time > 0.0 else data.spin_up_time
	spin_progress = maxf(spin_progress - delta / maxf(down_time, 0.001), 0.0)


func _step_overheat_lockout(delta: float) -> void:
	if data.is_beam:
		var total := data.beam_overheat_cooldown_time if data.beam_overheat_cooldown_time > 0.0 else 1.6
		_overheat_left = maxf(_overheat_left - delta, 0.0)
		var frac := clampf(_overheat_left / maxf(total, 0.001), 0.0, 1.0)
		beam_heat = frac
		beam_overheat_pressure = frac
		if _overheat_left <= COOLDOWN_EPSILON:
			beam_heat = 0.0
			beam_overheat_pressure = 0.0
			_overheat_left = 0.0
			_state = ActionState.IDLE
			if ammo <= 0 and reserve != 0 and data.magazine_size > 0 and trigger_enabled:
				try_reload(true)
		return
	if data.overheat_cooldown_time > 0.0:
		_overheat_left = maxf(_overheat_left - delta, 0.0)
		overheat_heat = clampf(_overheat_left / data.overheat_cooldown_time, 0.0, 1.0)
		if _overheat_left <= COOLDOWN_EPSILON:
			overheat_heat = 0.0
			_state = ActionState.IDLE
	else:
		var rate := data.overheat_cool_rate if data.overheat_cool_rate > 0.0 else 0.5
		overheat_heat = maxf(overheat_heat - rate * delta, 0.0)
		if overheat_heat <= COOLDOWN_EPSILON:
			overheat_heat = 0.0
			_state = ActionState.IDLE


func _enter_beam_overheat_lockout() -> void:
	_stop_beam()
	_state = ActionState.OVERHEATED
	_overheat_left = data.beam_overheat_cooldown_time if data.beam_overheat_cooldown_time > 0.0 else 1.6
	beam_heat = 1.0
	beam_overheat_pressure = 1.0
	if _overheat_vent_sound == null:
		_overheat_vent_sound = ProceduralAudio.generate("laser_overheat_vent")
	_play_handling(_overheat_vent_sound, -2.0)
	_kick_view(1.35)
	shake.emit(0.30, 0.015, 0.22)
	_sync_view_thermal_state()


func _sync_view_thermal_state() -> void:
	if data == null or not is_instance_valid(_view) or not _view.has_method("set_thermal_state"):
		return
	if data.is_beam:
		_view.set_thermal_state(beam_heat, beam_overheat_pressure, is_overheated())
	elif data.overheat_per_shot > 0.0:
		_view.set_thermal_state(overheat_heat, spin_progress, is_overheated())


func _cool_overheat(delta: float) -> void:
	if overheat_heat <= 0.0 or data == null or data.overheat_cool_rate <= 0.0:
		return
	overheat_heat = maxf(overheat_heat - data.overheat_cool_rate * delta, 0.0)


func _step_beam(delta: float) -> void:
	_state = ActionState.BEAMING
	var heat_rate := data.beam_heat_rate if data.beam_heat_rate > 0.0 \
		else (1.0 / data.beam_ramp_time if data.beam_ramp_time > 0.0 else 0.0)
	if _energy_hammers != null:
		heat_rate = _energy_hammers.effective_beam_heat_rate(heat_rate)
		_energy_hammers.on_beam_firing()
	var heat_before := beam_heat
	beam_heat = minf(beam_heat + heat_rate * delta, 1.0)
	var mid_heat := (heat_before + beam_heat) * 0.5
	var ramp_scale := lerpf(1.0, maxf(data.beam_max_damage_scale, 1.0), mid_heat)
	var lockout_blocked := _energy_hammers != null and _energy_hammers.blocks_beam_overheat_lockout()
	if data.beam_overheat_dwell > 0.0 and beam_heat >= 1.0 - 0.0001:
		if lockout_blocked:
			beam_overheat_pressure = 0.0
		else:
			var redline_delta := delta
			if heat_before < 1.0 - 0.0001 and heat_rate > 0.0:
				redline_delta = maxf(delta - (1.0 - heat_before) / heat_rate, 0.0)
			if redline_delta > 0.0:
				var pressure_step := (redline_delta / data.beam_overheat_dwell) * maxf(_level_special_mul("beam_heat_mul"), 0.1)
				beam_overheat_pressure = minf(beam_overheat_pressure + pressure_step, 1.0)
	else:
		beam_overheat_pressure = maxf(beam_overheat_pressure - delta * 1.6, 0.0)

	var heat_stress := clampf((beam_heat - 0.70) / 0.30, 0.0, 1.0)
	_beam_sway_time += delta
	var ray_origin := camera.global_position
	var dir := -camera.global_basis.z
	if heat_stress > 0.0 and data.beam_high_heat_sway_degrees > 0.0:
		var amp := deg_to_rad(data.beam_high_heat_sway_degrees * heat_stress * (1.0 + 0.35 * beam_overheat_pressure))
		var yaw_off := sin(_beam_sway_time * 17.3) * amp
		var pitch_off := cos(_beam_sway_time * 23.1) * amp * 0.75
		dir = dir.rotated(camera.global_basis.y, yaw_off).rotated(camera.global_basis.x, pitch_off).normalized()
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + dir * data.max_range, SHOOT_MASK)
	if shooter != null:
		query.exclude = [shooter.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_beam_origin = _muzzle_position(ray_origin)
	_beam_hitting = not hit.is_empty()
	_beam_end = hit.position if _beam_hitting else ray_origin + dir * data.max_range
	_beam_hit_normal = hit.normal if _beam_hitting else -dir
	_beam_hit_collider = hit.collider if _beam_hitting else null
	_beam_spark_phase += delta

	var tick_interval := maxf(data.beam_tick_interval, 0.02)
	_beam_fx_left = maxf(_beam_fx_left - delta, 0.0)
	var fx_tick := _beam_fx_left <= COOLDOWN_EPSILON
	_update_beam_audio(delta, _beam_hitting and is_instance_valid(_beam_hit_collider) and _beam_hit_collider is Hitbox)
	if fx_tick:
		_beam_fx_left = tick_interval
		Events.gunshot.emit(global_position)
		if heat_stress > 0.0 and data.beam_high_heat_shake_degrees > 0.0:
			_kick_view(0.35 + 0.55 * heat_stress)
			shake.emit(
				data.beam_high_heat_shake_degrees * heat_stress * (1.0 + 0.4 * beam_overheat_pressure),
				data.shake_fov_punch * heat_stress,
				maxf(data.shake_duration, 0.06)
			)
		if _flash != null:
			_flash.rotation.z = _feel_rng.randf() * TAU
			_flash.visible = true
			_flash_left = minf(tick_interval, 0.05)

	var effects_parent := _effects_parent()
	var primary_beam_damage := 0.0
	if _beam_hitting:
		var collider: Variant = _beam_hit_collider
		if is_instance_valid(collider) and collider is Hitbox:
			var hitbox := collider as Hitbox
			var distance := ray_origin.distance_to(hit.position)
			var damage := data.beam_dps * delta * ramp_scale * _level_damage_mul() * _stat(Stats.DAMAGE) * _stat(Stats.PRIMARY_DAMAGE) * _effective_fire_rate() * _falloff(distance)
			primary_beam_damage = damage
			if damage > 0.0:
				var body_part := hitbox.body_part
				if can_ads() and aiming and body_part == Hitbox.BodyPart.HEAD:
					damage *= _level_special_mul("ads_crit_mul")
				var ctx := {
					"kind": &"gun",
					"tag": &"gun",
					"proc_depth": 0,
					"source": shooter,
					"target": hitbox.health.get_parent() if hitbox.health != null else null,
					"health": hitbox.health,
					"hitbox": hitbox,
					"position": hit.position,
					"direction": dir,
					"damage": damage,
					"base_damage": damage,
					"weakpoint_multiplier": data.weakpoint_multiplier,
					"body_part": body_part,
					"critical": false,
					"critical_multiplier": 1.0,
					"cancelled": false,
					"damage_scaled": true,
					"beam": true,
				}
				_boon(&"hit_before", ctx)
				_apply_fallback_crit(ctx)
				var hp_before := hitbox.health.health if hitbox.health != null else 0.0
				var shield_before := hitbox.health.shield_points if hitbox.health != null else 0.0
				var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(ctx.damage, 0.0), shooter, hit.position, dir, false, ctx)
				var hitbox_valid := is_instance_valid(hitbox)
				var health_valid := hitbox_valid and is_instance_valid(hitbox.health)
				var shield_after := hitbox.health.shield_points if health_valid else 0.0
				ctx.dealt = minf(dealt, hp_before)
				ctx.killed = (not health_valid and hp_before > 0.0 and dealt > 0.0) or (health_valid and hitbox.health.is_dead())
				_boon(&"hit_after", ctx)
				hitbox_valid = is_instance_valid(hitbox)
				if not ctx.cancelled and fx_tick:
					if hitbox_valid and hitbox.surface_blocked:
						CRYSTAL_IMPACT.spawn_deflect(effects_parent, hit.position, hit.normal)
						hit_blocked.emit(hit.position, hit.normal)
					elif hitbox_valid and hitbox.surface_evaded:
						hit_evaded.emit(hit.position)
					else:
						CRYSTAL_IMPACT.spawn(effects_parent, hit.position, hit.normal,
							body_part == Hitbox.BodyPart.HEAD)
				if shield_before > 0.0 and shield_after < shield_before and (fx_tick or shield_after <= 0.0):
					shield_hit.emit(shield_after <= 0.0)
				if dealt > 0.0 and (fx_tick or ctx.killed):
					hit_landed.emit(body_part == Hitbox.BodyPart.HEAD, ctx.killed)
		elif fx_tick:
			if is_instance_valid(collider) and (collider as Object).has_meta(&"prism_refractor_tower"):
				CRYSTAL_IMPACT.spawn_deflect(effects_parent, hit.position, hit.normal)
			else:
				Impact.spawn(effects_parent, hit.position, hit.normal, false, false)

	_update_beam_visual()
	if _energy_hammers != null and not active_hammers.is_empty():
		_energy_hammers.on_beam_tick(delta, ray_origin, dir, hit, ramp_scale, primary_beam_damage, fx_tick)
	var valid_beam_collider: Object = _beam_hit_collider if is_instance_valid(_beam_hit_collider) else null
	_aspect(&"beam_tick", {
		"weapon": self,
		"source": shooter,
		"delta": delta,
		"origin": _beam_origin,
		"end": _beam_end,
		"direction": dir,
		"hitting": _beam_hitting,
		"collider": valid_beam_collider,
		"heat": beam_heat,
		"ramp_scale": ramp_scale,
		"fx_tick": fx_tick,
	})
	if hammer_hook.is_valid() and not active_hammers.is_empty():
		_hammer(&"beam_tick", {
			"weapon": self,
			"source": shooter,
			"delta": delta,
			"origin": _beam_origin,
			"end": _beam_end,
			"direction": dir,
			"hitting": _beam_hitting,
			"collider": valid_beam_collider,
			"heat": beam_heat,
			"ramp_scale": ramp_scale,
		})

	var will_overheat := data.beam_overheat_dwell > 0.0 \
		and beam_overheat_pressure >= 1.0 - 0.0001 and not lockout_blocked
	if data.magazine_size > 0:
		_beam_ammo_accum += delta / tick_interval * _level_special_mul("beam_heat_mul")
		var spend := int(_beam_ammo_accum + COOLDOWN_EPSILON)
		if spend > 0:
			_beam_ammo_accum = maxf(_beam_ammo_accum - float(spend), 0.0)
			ammo = maxi(ammo - spend, 0)
			_play_low_ammo_if_needed()
			ammo_changed.emit(ammo, reserve)
			if ammo <= 0 and not will_overheat:
				_stop_beam()
				if reserve != 0:
					try_reload(true)

	if will_overheat and is_beam_active():
		_enter_beam_overheat_lockout()


func _stop_beam() -> void:
	_stop_beam_audio()
	if _state == ActionState.BEAMING:
		_state = ActionState.IDLE
	_beam_hitting = false
	_beam_hit_collider = null
	_beam_fx_left = 0.0
	_beam_sway_time = 0.0
	if is_instance_valid(_beam_hit_light):
		_beam_hit_light.light_energy = 0.0
		_beam_hit_light.visible = false
	if is_instance_valid(_beam_hit_sparks_root):
		_beam_hit_sparks_root.visible = false
	if is_instance_valid(_beam_visual):
		_beam_visual.visible = false
	if is_instance_valid(_muzzle_rig):
		_muzzle_rig.set_continuous_beam(false, 0.0)
	if _energy_hammers != null:
		_energy_hammers.on_beam_stopped()


func _cool_beam(delta: float) -> void:
	if data == null:
		return
	if beam_overheat_pressure > 0.0:
		beam_overheat_pressure = maxf(beam_overheat_pressure - delta * 1.8, 0.0)
	if beam_heat <= 0.0:
		return
	var cool_delta := _energy_hammers.consume_beam_cool_delta(delta) if _energy_hammers != null else delta
	if cool_delta <= 0.0:
		return
	var cool_rate := data.beam_cool_rate if data.beam_cool_rate > 0.0 \
		else (data.beam_heat_rate if data.beam_heat_rate > 0.0 else 0.5)
	var heat_mul := maxf(_level_special_mul("beam_heat_mul"), 0.1)
	beam_heat = maxf(beam_heat - (cool_rate / heat_mul) * cool_delta, 0.0)
	if hammer_hook.is_valid() and not active_hammers.is_empty():
		_hammer(&"beam_cool", {"weapon": self, "delta": delta, "heat": beam_heat})


func _trigger_muzzle_rig() -> void:
	if not is_instance_valid(_muzzle_rig):
		return
	var wid := data.weapon_id if data != null else "obsidian_pistol"
	var heat := beam_heat if (data != null and data.is_beam) else overheat_heat
	var core := equipped_gun_core()
	var override := Color(-1, 0, 0, 0)
	if core != null:
		override = Projectile.realm_tint(StringName(RunDirector.REALMS[core.sin]))
	_muzzle_rig.trigger_shot(wid, heat, override)


func trigger_muzzle_vfx_for_preview(weapon_id: String, heat: float = 0.0) -> void:
	if is_instance_valid(_muzzle_rig):
		_muzzle_rig.freeze_at_peak(weapon_id, heat)


func _ensure_beam_visual() -> void:
	var ver := WeaponVFXStyle.preset_version()
	if is_instance_valid(_beam_visual):
		if _beam_preset_ver != ver:
			_apply_beam_preset_materials()
		return
	_beam_visual = Node3D.new()
	_beam_visual.name = "BeamVisual"
	_beam_visual.top_level = true

	var cyl := WeaponVFXStyle.beam_cylinder_mesh(16)
	_beam_outer = MeshInstance3D.new()
	_beam_outer.name = "OuterGlow"
	_beam_outer.mesh = cyl
	_beam_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_visual.add_child(_beam_outer)

	_beam_core = MeshInstance3D.new()
	_beam_core.name = "InnerCore"
	_beam_core.mesh = cyl
	_beam_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_visual.add_child(_beam_core)

	_beam_arc = MeshInstance3D.new()
	_beam_arc.name = "ArcVeil"
	_beam_arc.mesh = cyl
	_beam_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_visual.add_child(_beam_arc)

	_beam_dark_sheath = MeshInstance3D.new()
	_beam_dark_sheath.name = "DarkSheath"
	_beam_dark_sheath.mesh = cyl
	_beam_dark_sheath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_visual.add_child(_beam_dark_sheath)

	_beam_hit_glow = MeshInstance3D.new()
	_beam_hit_glow.name = "HitGlow"
	_beam_hit_glow.mesh = WeaponVFXStyle.unit_quad_mesh()
	_beam_hit_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_visual.add_child(_beam_hit_glow)

	_beam_hit_ring = MeshInstance3D.new()
	_beam_hit_ring.name = "HitRing"
	_beam_hit_ring.mesh = WeaponVFXStyle.unit_quad_mesh()
	_beam_hit_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_visual.add_child(_beam_hit_ring)

	_beam_hit_light = OmniLight3D.new()
	_beam_hit_light.name = "HitLight"
	_beam_hit_light.light_energy = 0.0
	_beam_hit_light.omni_range = BEAM_HIT_LIGHT_RANGE
	_beam_hit_light.omni_attenuation = 1.25
	_beam_hit_light.shadow_enabled = false
	_beam_hit_light.visible = false
	_beam_visual.add_child(_beam_hit_light)

	_beam_hit_sparks_root = Node3D.new()
	_beam_hit_sparks_root.name = "HitSparks"
	_beam_hit_sparks_root.visible = false
	_beam_visual.add_child(_beam_hit_sparks_root)
	_beam_hit_sparks.clear()
	var streak_mesh := WeaponVFXStyle.cross_streak_mesh()
	for i in BEAM_HIT_SPARK_COUNT:
		var sp := MeshInstance3D.new()
		sp.name = "BeamHitSpark_%d" % i
		sp.mesh = streak_mesh
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.visible = false
		_beam_hit_sparks_root.add_child(sp)
		_beam_hit_sparks.append(sp)

	_apply_beam_preset_materials()
	add_child(_beam_visual)


func _apply_beam_preset_materials() -> void:
	_beam_preset_ver = WeaponVFXStyle.preset_version()
	var p := WeaponVFXStyle.params()
	_beam_core_mat = WeaponVFXStyle.make_beam_material(0.0)
	_beam_outer_mat = WeaponVFXStyle.make_beam_material(1.0)
	_beam_arc_mat = WeaponVFXStyle.make_beam_material(2.0)
	_beam_dark_sheath_mat = WeaponVFXStyle.make_beam_sheath_material(0.28)
	_beam_core.material_override = _beam_core_mat
	_beam_outer.material_override = _beam_outer_mat
	_beam_arc.material_override = _beam_arc_mat
	if is_instance_valid(_beam_dark_sheath):
		_beam_dark_sheath.material_override = _beam_dark_sheath_mat

	_beam_hit_mat = WeaponVFXStyle.make_impact_burst_material(
		p["beam_cold_outer"], p["beam_cold_mid"], Color(1.0, 0.99, 0.96),
		0.0, float(p["beam_hdr"]) * 1.15, true, 1.7
	)
	_beam_hit_mat.set_shader_parameter("progress", 0.12)
	_beam_hit_glow.material_override = _beam_hit_mat

	_beam_hit_ring_mat = WeaponVFXStyle.make_impact_burst_material(
		p["beam_cold_outer"], p["beam_cold_mid"], Color(1.0, 0.99, 0.96),
		1.0, float(p["beam_hdr"]) * 0.85, false, 4.3
	)
	_beam_hit_ring_mat.set_shader_parameter("progress", 0.34)
	_beam_hit_ring_mat.set_shader_parameter("ring_thickness", 0.10)
	_beam_hit_ring.material_override = _beam_hit_ring_mat

	_beam_hit_spark_mat = WeaponVFXStyle.make_ballistic_material(
		p["beam_hot_mid"], float(p["beam_hdr"]) * 1.05, 0.0, 0.95, 0.60
	)
	for sp in _beam_hit_sparks:
		if is_instance_valid(sp):
			sp.material_override = _beam_hit_spark_mat


func _update_beam_visual() -> void:
	_ensure_beam_visual()
	var span := _beam_end - _beam_origin
	var raw_length := span.length()
	var length := maxf(raw_length, 0.01)
	var axis_y := span / raw_length if raw_length > 0.0001 else -camera.global_basis.z
	var ref_up := Vector3.UP if absf(axis_y.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var axis_x := ref_up.cross(axis_y).normalized()
	var axis_z := axis_x.cross(axis_y).normalized()
	var midpoint := (_beam_origin + _beam_end) * 0.5
	_beam_visual.global_transform = Transform3D(Basis(axis_x, axis_y, axis_z), midpoint)

	var is_arc := WeaponVFXStyle.is_deadzone_arc()
	# Narrow white-hot HDR spine by ~25% to eliminate thick fluorescent-tube look
	var core_r := lerpf(0.0095, 0.0145, beam_heat) if is_arc else lerpf(0.010, 0.0165, beam_heat)
	var outer_r := lerpf(0.030, 0.044, beam_heat) if is_arc else lerpf(0.034, 0.050, beam_heat)
	var arc_r := lerpf(0.050, 0.072, beam_heat) if is_arc else lerpf(0.054, 0.082, beam_heat)
	var sheath_r := lerpf(0.044, 0.066, beam_heat)
	_beam_core.transform = Transform3D(Basis.from_scale(Vector3(core_r, length, core_r)), Vector3.ZERO)
	_beam_outer.transform = Transform3D(Basis.from_scale(Vector3(outer_r, length, outer_r)), Vector3.ZERO)
	_beam_arc.transform = Transform3D(Basis.from_scale(Vector3(arc_r, length, arc_r)), Vector3.ZERO)
	if is_instance_valid(_beam_dark_sheath):
		_beam_dark_sheath.transform = Transform3D(Basis.from_scale(Vector3(sheath_r, length, sheath_r)), Vector3.ZERO)

	var p := WeaponVFXStyle.params()
	var cold_out: Color = p["beam_cold_outer"]
	var cold_mid: Color = p["beam_cold_mid"]
	var core := equipped_gun_core()
	if core != null:
		var tint := Projectile.realm_tint(StringName(RunDirector.REALMS[core.sin]))
		var ramp := WeaponVFXStyle.thermal_ramp_from_tint(tint)
		cold_out = ramp["outer"]
		cold_mid = ramp["mid"]
	var hot_out: Color = p["beam_hot_outer"]
	var hot_mid: Color = p["beam_hot_mid"]

	for mat: ShaderMaterial in [_beam_core_mat, _beam_outer_mat, _beam_arc_mat]:
		mat.set_shader_parameter("cold_outer", cold_out)
		mat.set_shader_parameter("cold_mid", cold_mid)
		mat.set_shader_parameter("hot_outer", hot_out)
		mat.set_shader_parameter("hot_mid", hot_mid)
		mat.set_shader_parameter("heat", beam_heat)
		mat.set_shader_parameter("beam_length", length)
	_beam_outer_mat.set_shader_parameter("opacity", 0.72 if is_arc else 0.90)
	_beam_arc_mat.set_shader_parameter("opacity", 0.78 if is_arc else 0.84)
	if _beam_dark_sheath_mat != null:
		_beam_dark_sheath_mat.set_shader_parameter("heat", beam_heat)
		_beam_dark_sheath_mat.set_shader_parameter("beam_length", length)

	var cur_out := cold_out.lerp(hot_out, beam_heat)
	var cur_mid := cold_mid.lerp(hot_mid, beam_heat)
	_beam_hit_mat.set_shader_parameter("outer_color", cur_out)
	_beam_hit_mat.set_shader_parameter("mid_color", cur_mid)
	_beam_hit_mat.set_shader_parameter("hdr_peak", float(p["beam_hdr"]) * lerpf(1.0, 1.45, beam_heat))
	_beam_hit_ring_mat.set_shader_parameter("outer_color", cur_out)
	_beam_hit_ring_mat.set_shader_parameter("mid_color", cur_mid)
	_beam_hit_ring_mat.set_shader_parameter("progress", clampf(0.28 + beam_heat * 0.24, 0.15, 0.72))

	_beam_hit_glow.visible = _beam_hitting
	_beam_hit_ring.visible = _beam_hitting
	if is_instance_valid(_beam_hit_sparks_root):
		_beam_hit_sparks_root.visible = _beam_hitting
	if _beam_hitting:
		var end_local := Vector3(0.0, length * 0.5, 0.0)
		_beam_hit_glow.position = end_local
		var glow_s := lerpf(0.38, 0.78, beam_heat) * (1.28 if is_arc else 1.0)
		_beam_hit_glow.scale = Vector3.ONE * glow_s
		_beam_hit_ring.position = end_local - Vector3(0.0, 0.03, 0.0)
		_beam_hit_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		_beam_hit_ring.scale = Vector3.ONE * (glow_s * 1.45)

		if is_instance_valid(_beam_hit_light):
			_beam_hit_light.position = end_local - Vector3(0.0, minf(0.12, length * 0.25), 0.0)
			_beam_hit_light.light_color = cur_mid.lerp(Color(1.0, 0.94, 0.80), 0.40)
			_beam_hit_light.omni_range = BEAM_HIT_LIGHT_RANGE
			_beam_hit_light.shadow_enabled = false
			var flicker := 0.92 + 0.08 * sin(_beam_spark_phase * 42.0)
			_beam_hit_light.light_energy = lerpf(4.8, 6.8, beam_heat) * flicker
			_beam_hit_light.visible = true

		if _beam_hit_spark_mat != null:
			_beam_hit_spark_mat.set_shader_parameter("outer_color", cur_out)
			_beam_hit_spark_mat.set_shader_parameter("mid_color", cur_mid)
			_beam_hit_spark_mat.set_shader_parameter("thermal_cool", lerpf(0.12, 0.45, beam_heat))
		if is_instance_valid(_beam_hit_sparks_root):
			_beam_hit_sparks_root.position = end_local - Vector3(0.0, 0.02, 0.0)
			var local_n := _beam_visual.global_basis.inverse() * _beam_hit_normal
			if local_n.length_squared() < 0.001:
				local_n = Vector3(0.0, -1.0, 0.0)
			else:
				local_n = local_n.normalized()
			var n_ref := Vector3.UP if absf(local_n.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
			var t_u := local_n.cross(n_ref).normalized()
			var t_v := local_n.cross(t_u).normalized()
			var rate := lerpf(5.2, 9.4, beam_heat)
			for i in _beam_hit_sparks.size():
				var sp := _beam_hit_sparks[i]
				var fi := float(i)
				var cycle := fposmod(_beam_spark_phase * rate + fi * 0.371, 1.0)
				var az := fi * 2.39996 + floorf(_beam_spark_phase * rate + fi * 0.371) * 1.73
				var elev := 0.32 + 0.52 * fposmod(fi * 0.43 + 0.19, 1.0)
				var dir_local := (local_n * elev + (t_u * cos(az) + t_v * sin(az)) * (1.0 - elev * 0.45)).normalized()
				var speed := lerpf(1.2, 2.5, beam_heat) * (0.75 + 0.45 * fposmod(fi * 0.61, 1.0))
				sp.position = dir_local * (0.04 + cycle * speed * 0.32)
				var up_s := Vector3.UP if absf(dir_local.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
				sp.basis = Basis.looking_at(dir_local, up_s)
				var env := sin(cycle * PI)
				var slen := lerpf(0.14, 0.34, beam_heat) * (0.65 + 0.55 * env)
				sp.scale = Vector3(0.016 * env, 0.016 * env, slen)
				sp.visible = env > 0.05
	elif is_instance_valid(_beam_hit_light):
		_beam_hit_light.light_energy = 0.0
		_beam_hit_light.visible = false

	if is_instance_valid(_muzzle_rig):
		_muzzle_rig.set_continuous_beam(true, beam_heat)
	_beam_visual.visible = true


## One hit ray, separate from the visual recoil camera.
func _shoot_ray(origin: Vector3, direction: Vector3) -> void:
	var range_mul := maxf(float(_shot_context.get("range_multiplier", 1.0)), 0.1)
	var max_dist := data.max_range * range_mul
	var pierce_count := int(_shot_context.get("pierce_count", 0))
	var max_hits := 24 if pierce_count < 0 else (1 + pierce_count)
	var effects_parent := _effects_parent()
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	if shooter != null:
		exclude.append(shooter.get_rid())
	var cur_origin := origin
	var end_point := origin + direction * max_dist
	var visual_end := end_point
	var hits_landed := 0
	var seen_healths: Dictionary = {}

	while hits_landed < max_hits:
		if cur_origin.distance_squared_to(end_point) < 0.0025:
			break
		var query := PhysicsRayQueryParameters3D.create(cur_origin, end_point, SHOOT_MASK, exclude)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		visual_end = hit.position
		var collider: Object = hit.collider
		if collider is Hitbox:
			var hitbox := collider as Hitbox
			var hid := hitbox.health.get_instance_id() if hitbox.health != null else 0
			exclude.append(hit.rid)
			if hitbox.health != null:
				var owner_node := hitbox.health.get_parent()
				if is_instance_valid(owner_node):
					for child in owner_node.find_children("*", "Hitbox", true, false):
						exclude.append((child as Hitbox).get_rid())
			if hid != 0 and seen_healths.has(hid):
				cur_origin = hit.position + direction * 0.05
				continue
			if hid != 0:
				seen_healths[hid] = true
			hits_landed += 1
			var distance := origin.distance_to(hit.position)
			var damage := data.damage * _level_damage_mul() * _stat(Stats.DAMAGE) * _stat(Stats.PRIMARY_DAMAGE) \
				* _falloff(distance / range_mul) * float(_shot_context.get("damage_multiplier", 1.0))
			if can_ads() and aiming and hitbox.body_part == Hitbox.BodyPart.HEAD:
				damage *= _level_special_mul("ads_crit_mul")
			var ctx := {"kind": &"gun", "tag": &"gun", "proc_depth": 0, "source": shooter,
				"target": hitbox.health.get_parent(), "health": hitbox.health, "hitbox": hitbox,
				"position": hit.position, "direction": direction, "damage": damage, "base_damage": damage,
				"weakpoint_multiplier": data.weakpoint_multiplier,
				"body_part": hitbox.body_part, "critical": false, "critical_multiplier": 1.0, "cancelled": false,
				"damage_scaled": true, "shot_flags": _shot_context}
			_boon(&"hit_before", ctx)
			_hammer(&"hit_before", ctx)
			_aspect(&"hit_before", ctx)
			_apply_fallback_crit(ctx)
			var hp_before := hitbox.health.health
			var shield_before := hitbox.health.shield_points
			var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(ctx.damage, 0.0), shooter, hit.position, direction, true, ctx)
			var shield_after := hitbox.health.shield_points
			ctx.dealt = minf(dealt, hp_before)
			ctx.killed = hitbox.health.is_dead()
			_boon(&"hit_after", ctx)
			_hammer(&"hit_after", ctx)
			_aspect(&"hit_after", ctx)
			if not ctx.cancelled:
				if hitbox.surface_blocked:
					CRYSTAL_IMPACT.spawn_deflect(effects_parent, hit.position, hit.normal)
					hit_blocked.emit(hit.position, hit.normal)
				elif hitbox.surface_evaded:
					hit_evaded.emit(hit.position)
				else:
					CRYSTAL_IMPACT.spawn(effects_parent, hit.position, hit.normal,
						hitbox.body_part == Hitbox.BodyPart.HEAD)
			if shield_before > 0.0 and shield_after < shield_before:
				shield_hit.emit(shield_after <= 0.0)
			if dealt > 0.0:
				hit_landed.emit(hitbox.body_part == Hitbox.BodyPart.HEAD, hitbox.health.is_dead())
				if ctx.killed and _energy_hammers != null:
					_energy_hammers.on_energy_kill()
			if hits_landed >= max_hits:
				break
			cur_origin = hit.position + direction * 0.05
			visual_end = end_point
		else:
			Impact.spawn(effects_parent, hit.position, hit.normal, false, _detail_left > 0)
			if not active_hammers.is_empty():
				_hammer(&"world_hit", {"weapon": self, "source": shooter, "position": hit.position, "normal": hit.normal, "direction": direction})
			break

	if _tracers_left > 0:
		_tracers_left -= 1
		var tracer_handled := false
		var style := StringName(_shot_context.get("tracer_style", &""))
		if style != &"" and not active_hammers.is_empty():
			var tctx := {"weapon": self, "style": style, "from": _muzzle_position(origin), "to": visual_end, "handled": false}
			_hammer(&"spawn_tracer", tctx)
			tracer_handled = bool(tctx.get("handled", false))
		if not tracer_handled:
			Tracer.spawn(effects_parent, _muzzle_position(origin), visual_end, _realm_tracer_tint())
	_detail_left -= 1


func _apply_fallback_crit(ctx: Dictionary) -> void:
	if stats == null:
		return
	if ctx.get("cancelled", false) or ctx.get("critical", false) or ctx.get("rift_crit_checked", false) or ctx.get("skip_crit", false):
		return
	ctx["rift_crit_checked"] = true
	var chance := clampf(stats.get_value(Stats.CRIT_CHANCE) + float(ctx.get("crit_chance_add", 0.0)), 0.0, 1.0)
	if chance <= 0.0:
		return
	if _crit_rng.randf() < chance:
		var mult := maxf(stats.get_value(Stats.CRIT_MULTIPLIER), 1.0)
		ctx.damage = float(ctx.damage) * mult
		ctx.critical = true
		ctx.critical_multiplier = mult


func _effects_parent() -> Node:
	return get_tree().current_scene if get_tree().current_scene != null else get_tree().root


func _falloff(distance: float) -> float:
	if distance <= data.falloff_start:
		return 1.0
	if distance >= data.falloff_end:
		return data.min_damage_scale
	var t := (distance - data.falloff_start) / maxf(data.falloff_end - data.falloff_start, 0.001)
	return lerpf(1.0, data.min_damage_scale, t)


func _spread_direction(direction: Vector3, degrees: float) -> Vector3:
	if degrees <= 0.0:
		return direction
	var rad := deg_to_rad(degrees)
	var basis := camera.global_basis
	return direction.rotated(basis.x, randf_range(-rad, rad)).rotated(basis.y, randf_range(-rad, rad)).normalized()


func _stat(stat: StringName) -> float:
	return stats.get_value(stat) if stats != null else 1.0


func _level_spec() -> WeaponCatalog.WeaponLevelSpec:
	var id := data.weapon_id if data != null else ""
	if _cached_level_weapon_id != id or _cached_level_value != weapon_level:
		_cached_level_weapon_id = id
		_cached_level_value = weapon_level
		_cached_level_spec = WeaponCatalog.level_spec(id, weapon_level) if not id.is_empty() else null
	return _cached_level_spec


func _level_damage_mul() -> float:
	var spec := _level_spec()
	return spec.damage_mul if spec != null else 1.0


func _level_fire_rate_mul() -> float:
	var spec := _level_spec()
	return spec.fire_rate_mul if spec != null else 1.0


func _level_magazine_mul() -> float:
	var spec := _level_spec()
	return spec.magazine_mul if spec != null else 1.0


func _level_special_mul(key: String) -> float:
	if _runtime_special_muls.has(key):
		return float(_runtime_special_muls[key])
	var spec := _level_spec()
	if spec != null and spec.special_stat_key == key:
		return spec.special_stat_value
	return 1.0


func _effective_fire_rate() -> float:
	var hammer_mul := _energy_hammers.gatling_fire_rate_multiplier() if _energy_hammers != null else 1.0
	return maxf(_stat(Stats.FIRE_RATE) * _stat(Stats.PRIMARY_FIRE_RATE) * _level_fire_rate_mul() * hammer_mul, 0.001)


## Where a tracer or beam starts: the model's muzzle, or the eye when the model has none.
func _muzzle_position(fallback: Vector3) -> Vector3:
	if is_instance_valid(_muzzle) and _muzzle.is_inside_tree():
		return _muzzle.global_position
	if is_instance_valid(_view):
		_muzzle = _view.get_node_or_null("Muzzle") as Node3D
		if _muzzle != null:
			return _muzzle.global_position
	if is_instance_valid(_flash):
		var parent := _flash.get_parent() as Node3D
		if parent != null:
			return parent.global_position
	return fallback


## Player fire takes the colour of the realm whose GUN core is equipped, so the
## tracer only turns purple after taking the Fear gun core, gold with the Sloth
## one, blue with Sorrow and red with Wrath. No gun core keeps the stock tint.
func _realm_tracer_tint() -> Color:
	var core := equipped_gun_core()
	if core == null:
		return Tracer.DEFAULT_TINT
	var tint := Projectile.realm_tint(StringName(RunDirector.REALMS[core.sin]))
	return Color(tint.r, tint.g, tint.b, Tracer.DEFAULT_TINT.a)


func equipped_gun_core() -> BoonData:
	if boons == null:
		return null
	for slot in boons.slots:
		var boon_data: BoonData = slot.data
		if boon_data != null and boon_data.slot == BoonData.Slot.GUN and boon_data.core:
			return boon_data
	return null


func _play_shot_variant(variants: Array[AudioStreamWAV], fallback: AudioStream) -> void:
	if not variants.is_empty():
		var idx := _variant_seq % variants.size()
		_variant_seq += 1
		_play_shot(variants[idx])
	else:
		_play_shot(fallback)


func _play_fan_shot_variant() -> void:
	if _fan_shots_fired == 0:
		_fan_variant_seq = 0
	if not _fan_variants.is_empty():
		var idx := _fan_variant_seq % _fan_variants.size()
		_fan_variant_seq += 1
		_play_shot(_fan_variants[idx])
	else:
		_play_shot(ProceduralAudio.generate("gun_pistol_fan"))


func _play_low_ammo_if_needed() -> void:
	if _low_ammo_voice == null or data == null or data.magazine_size <= 0:
		return
	var cap := magazine_capacity()
	if cap <= 0:
		return
	var threshold := clampi(ceili(float(cap) * 0.25), 2, 12)
	if ammo > threshold:
		return
	var progress := clampf(1.0 - float(ammo) / float(threshold), 0.0, 1.0)
	_low_ammo_voice.pitch_scale = lerpf(0.94, 1.38, progress)
	_low_ammo_voice.volume_db = lerpf(-13.5, -4.5, progress)
	_low_ammo_voice.play()


func _play_shot(stream: AudioStream) -> void:
	if stream == null or _shot_voices.is_empty():
		return
	var voice := _shot_voices[_next_voice]
	var playing := 0
	for player in _shot_voices:
		if player.playing:
			playing += 1
	for offset in SHOT_VOICES:
		var candidate := _shot_voices[(_next_voice + offset) % SHOT_VOICES]
		if not candidate.playing:
			voice = candidate
			_next_voice = (_next_voice + offset) % SHOT_VOICES
			break
	_next_voice = (_next_voice + 1) % SHOT_VOICES
	if voice.stream != stream:
		voice.stream = stream
	voice.pitch_scale = 1.0 + _feel_rng.randf_range(-SHOT_PITCH_JITTER, SHOT_PITCH_JITTER)
	voice.volume_db = _feel_rng.randf_range(-SHOT_VOLUME_JITTER_DB, SHOT_VOLUME_JITTER_DB)
	if playing >= SHOT_VOICE_DUCK_COUNT:
		voice.volume_db += SHOT_VOICE_DUCK_DB
	voice.play()


func _play_handling(stream: AudioStream, volume_db := 0.0) -> void:
	if stream == null or _handling_voice == null:
		return
	_handling_voice.stream = stream
	_handling_voice.volume_db = volume_db
	_handling_voice.play()


## The viewmodel spring and the camera shake for one shot. Both shrink while
## aiming; both effects are presentation only.
func _kick_view(scale := 1.0) -> void:
	var feel := (data.aim_feel_scale if can_ads() and aiming else 1.0) * scale
	var pos_kick := Vector3(0.0, 0.0, data.view_kick_back) * feel
	var yaw_kick := _feel_rng.randf_range(-1.0, 1.0) * data.view_kick_yaw * feel
	var roll_sign := _roll_parity
	_roll_parity = -_roll_parity
	var roll_kick_val := (_feel_rng.randf_range(-1.0, 1.0) * data.view_kick_roll) * feel
	if data.view_torque_delay > 0.0 or data.view_torque_pitch_vel > 0.0:
		# Two-stage OW2 recoil: F0 straight-back Z shove + crisp small lift,
		# then delayed wrist-torque pitch & inward roll whip on the heavier spring.
		var immediate_rot := Vector3(data.view_kick_pitch * 0.30 * feel, yaw_kick, roll_kick_val * 0.35)
		var delayed_rot_vel := Vector3(
			data.view_torque_pitch_vel * feel,
			yaw_kick * 6.0,
			data.view_torque_roll_vel * feel * (1.0 if data.view_torque_roll_vel != 0.0 else roll_sign)
		)
		var pos_vel := Vector3(0.0, 0.0, data.view_z_vel_kick * feel)
		_spring.kick_two_stage(pos_kick, immediate_rot, delayed_rot_vel, data.view_torque_delay, pos_vel)
	else:
		_spring.kick(pos_kick, Vector3(data.view_kick_pitch * feel, yaw_kick, roll_kick_val))
	if not is_zero_approx(data.camera_roll_kick):
		roll_kick.emit(data.camera_roll_kick * feel * roll_sign)
	shake.emit(data.shake_degrees * feel, data.shake_fov_punch * feel, data.shake_duration)


func _placeholder_view() -> Node3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.06, 0.1, 0.5)
	mesh.mesh = box
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh


## Abilities may finish the current reassembly through the normal refill path.
func complete_reload() -> bool:
	if not is_reloading():
		return false
	_finish_reload()
	return true
