class_name Player
extends CharacterBody3D
## First-person movement, mouse look, aiming and recoil. Speeds are scaled by
## Stats.MOVE_SPEED; health and the weapon are child components. Tuning values
## are taken from origin/sheji/characters/player/player.gd.

@export var jog_speed := 4.4
## Jump apex is v² / (2g). The old 4.8 gave 0.64 m, which is *below* the 0.7 m
## height test on WrathShockwave (offset.y < 0.7): the player saw a ground wave
## coming, jumped, and still got hit every single time — the move read as
## impossible rather than demanding. 5.8 gives ~0.93 m, so the apex stays above
## the wave for roughly 0.32 s (0.16–0.48 s after take-off).
@export var jump_velocity := 5.8
@export var ground_accel := 14.0
@export var air_accel := 4.0
@export var gravity := 18.0
@export var mouse_sensitivity := 0.0022
## Multiplier on top of the look speed while aiming (the settings menu sets it).
## 1.0 keeps the game exactly as it was before the menu.
var ads_sensitivity := 1.0
@export var base_fov := 75.0
@export var fov_lerp_speed := 14.0
## A calm scene can keep locomotion and ShadowBody while holstering both weapons.
@export var combat_enabled := true

signal weapon_held_changed(held: bool)
signal weapon_equipped(weapon_id: String, weapon_level: int, aspect_id: String, aspect_rank: int)

## Seed of the shake's own random generator: what the player sees must never
## draw from the global sequence (ADR 0005).
const FEEL_SEED := 0x5A4E

## Getting hit flinches the rendering camera. Degrees grow with the share of
## max health taken; the cap keeps a burst from throwing the picture around.
const HURT_SHAKE_BASE := 0.72
const HURT_SHAKE_PER_HP := 9.0
const HURT_SHAKE_MAX := 2.5
const HURT_SHAKE_DURATION := 0.22
const HURT_ROLL_MIN_DEG := 1.8
const HURT_ROLL_MAX_DEG := 3.6
const HURT_PITCH_MIN_DEG := 1.1
const HURT_PITCH_MAX_DEG := 2.6
const HURT_KICK_DURATION := 0.24
const CURRENT_SINK_DEPTH := 1.18
const CURRENT_SINK_SPEED := 0.64
const CURRENT_RISE_SPEED := 2.9

## Read by Health to ignore friendly fire.
var team := 0
var boons: BoonManager
var realm_effects: RealmPlayerEffects
var fragments: PsycheFragments
var _hurt_kick_peak := Vector3.ZERO
var _hurt_kick_left := 0.0
var _hurt_kick_total := HURT_KICK_DURATION
var _hurt_roll_alt := 1.0
var _external_impulse := Vector3.ZERO
var _external_impulse_left := 0.0
var current_trapped := false
var _current_sink := 0.0
var _was_panicked := false
var equipped_weapon_id: String = WeaponCatalog.DEFAULT_WEAPON_ID
var equipped_weapon_level: int = WeaponCatalog.MIN_LEVEL
var equipped_aspect_id: String = ""
var equipped_aspect_rank: int = WeaponAspectCatalog.MIN_RANK
var active_hammers: Array[String] = []
var equipped_weapon_multipliers: Dictionary = {}
var _base_weapon_data: WeaponData
var _weapon_initialized := false
var _weapon_held := true
var _weapon_held_initialized := false
var cinematic_locked := false
## 坠落后被送回平台时的短暂“站稳”锁定：归位后若玩家仍按着方向键，
## 先原地停稳（松开方向键立即解除，最长 0.9 秒），避免刚回平台又立刻走出缺口。
const FALL_RECOVER_SETTLE := 0.9
var _fall_recover_lock := 0.0

## Independent sources take the strongest field, never multiply. Weak handles
## also restore walking speed if a caster disappears during a scene change.
var _stasis_sources: Dictionary = {}


func set_stasis_source(source: Node, multiplier: float) -> void:
	if is_instance_valid(source):
		_stasis_sources[source.get_instance_id()] = [weakref(source), clampf(multiplier, 0.75, 1.0)]


func clear_stasis_source(source: Node) -> void:
	if is_instance_valid(source):
		_stasis_sources.erase(source.get_instance_id())


func stasis_multiplier() -> float:
	var result := 1.0
	for id in _stasis_sources.keys():
		var entry: Array = _stasis_sources[id]
		var source: Node = entry[0].get_ref()
		if not is_instance_valid(source) or source.is_queued_for_deletion():
			_stasis_sources.erase(id)
		else:
			result = minf(result, entry[1])
	return result

var _pitch := 0.0
var _visual_kick := Vector2.ZERO
var _kick_origin := Vector2.ZERO
var _kick_left := 0.0
## Leftover forward push from a melee swing, drained over `_lunge_left`.
var _lunge := Vector3.ZERO
var _lunge_left := 0.0
## The dash overwrites horizontal velocity for `_dash_left`, same idea as the lunge.
var _dash_velocity := Vector3.ZERO
var _dash_left := 0.0
## Camera shake state, see _on_weapon_shake().
var _shake_degrees := 0.0
var _shake_left := 0.0
var _shake_total := 0.0
var _shake_unscaled := false
var _punch := 0.0
var _punch_left := 0.0
var _punch_total := 0.0
var _punch_unscaled := false
var _shake_phase := Vector3.ZERO
var _shake_time := 0.0
var _cam_roll := 0.0
var _cam_roll_vel := 0.0
var _feel_rng := RandomNumberGenerator.new()
var reduced_motion := false

@onready var stats: Stats = $Stats
@onready var health: Health = $Health
@onready var dash: PlayerDash = $Dash
@onready var weapon: Weapon = $Head/Camera3D/Weapon
@onready var melee: MeleeWeapon = $Head/Camera3D/Melee
@onready var shield: PlayerShield = $Shield
@onready var combat_traits: CombatTraits = $CombatTraits
@onready var _shadow_body: Node3D = $ShadowBody
@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera3D
## The camera that actually renders. `_camera` stays exactly where the player
## aims, and everything that reads the aim (rays, melee, throws) keeps reading
## it; shake and FOV punch only ever touch this child.
@onready var view_camera: Camera3D = $Head/Camera3D/ViewCamera


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_camera.fov = base_fov
	_feel_rng.seed = FEEL_SEED
	view_camera.fov = base_fov
	weapon.recoil.connect(_on_weapon_recoil)
	weapon.shake.connect(_on_weapon_shake)
	if weapon.has_signal(&"roll_kick"):
		weapon.connect(&"roll_kick", _on_weapon_roll_kick)
	melee.recoil.connect(_on_weapon_recoil)
	melee.shake.connect(_on_weapon_shake)
	melee.lunge.connect(_on_melee_lunge)
	melee.swing_started.connect(_on_melee_swing_started)
	melee.swing_finished.connect(_on_melee_swing_finished)
	melee.hit_landed.connect(_on_melee_hit_landed)
	Events.blade_parried.connect(_on_blade_parried)
	dash.dashing.connect(_on_dash)
	if is_instance_valid(shield) and shield.has_signal("activated"):
		shield.activated.connect(func():
			if is_instance_valid(weapon):
				weapon.notify_ability_switched()
		)
	health.died.connect(_on_died)
	health.damaged.connect(_on_hurt)
	boons = BoonManager.new()
	boons.name = "BoonManager"
	add_child(boons)
	boons.bind(self, stats, health, weapon, melee, dash)
	combat_traits.boons = boons
	boons.loadout_changed.connect(_on_boon_loadout_changed)
	_sync_weapon_boon_accent()
	DualBoonManager.install(boons)
	realm_effects = RealmPlayerEffects.new()
	realm_effects.name = "RealmEffects"
	add_child(realm_effects)
	realm_effects.bind(self)
	realm_effects.changed.connect(_on_realm_effects_changed)
	fragments = PsycheFragments.new()
	fragments.name = "PsycheFragments"
	add_child(fragments)
	fragments.bind(self)
	var crystal_feedback := CrystalCombatFeedback.new()
	crystal_feedback.name = "CrystalFeedback"
	add_child(crystal_feedback)
	crystal_feedback.bind(self)
	var focus := ADSFocus.new()
	focus.name = "ADSFocus"
	add_child(focus)
	focus.bind(self)
	var initial_weapon_id := WeaponCatalog.DEFAULT_WEAPON_ID
	var initial_weapon_level := WeaponCatalog.MIN_LEVEL
	var initial_aspect_id := ""
	var initial_aspect_rank := -1
	if MetaProgression != null and WeaponCatalog.is_valid(MetaProgression.equipped_weapon):
		initial_weapon_id = MetaProgression.equipped_weapon
		initial_weapon_level = maxi(MetaProgression.get_weapon_level(initial_weapon_id), WeaponCatalog.MIN_LEVEL)
		initial_aspect_id = MetaProgression.get_equipped_aspect(initial_weapon_id)
		initial_aspect_rank = MetaProgression.get_aspect_rank(initial_aspect_id)
	_weapon_held = combat_enabled
	equip_weapon(initial_weapon_id, initial_weapon_level, initial_aspect_id, initial_aspect_rank)
	set_weapon_held(combat_enabled)
	if not combat_enabled:
		melee.deactivate()
		melee.hide()
		shield.set_process(false)
		combat_traits.set_process(false)


func is_weapon_held() -> bool:
	return _weapon_held


func set_cinematic_locked(locked: bool) -> void:
	if cinematic_locked == locked:
		return
	cinematic_locked = locked
	if locked:
		cancel_forced_movement()
		velocity = Vector3.ZERO
		_external_impulse = Vector3.ZERO
		_external_impulse_left = 0.0
		_shake_left = 0.0
		_punch_left = 0.0
		if is_instance_valid(weapon):
			weapon.aiming = false
			weapon.trigger_enabled = false
			weapon.set_secondary_spin_held(false)
			weapon.set_secondary_spin_blocked(true)
		if is_instance_valid(melee):
			melee.cancel()
			melee.set_process(false)
		if is_instance_valid(dash):
			dash.set_physics_process(false)
	else:
		if is_instance_valid(dash):
			dash.set_physics_process(not health.is_dead())
		if is_instance_valid(melee):
			melee.set_process(combat_enabled and not health.is_dead())
		if is_instance_valid(weapon):
			weapon.trigger_enabled = combat_enabled and _weapon_held and not health.is_dead()
			weapon.set_secondary_spin_blocked(not combat_enabled or not _weapon_held or health.is_dead())
		if is_instance_valid(_camera):
			_camera.fov = base_fov
		if is_instance_valid(view_camera):
			view_camera.transform = Transform3D.IDENTITY
			view_camera.fov = base_fov


func set_weapon_held(held: bool) -> void:
	var changed := _weapon_held_initialized and _weapon_held != held
	var raised_from_unarmed := _weapon_held_initialized and not _weapon_held and held
	_weapon_held = held
	_weapon_held_initialized = true
	if is_instance_valid(weapon):
		weapon.visible = held
		weapon.trigger_enabled = combat_enabled and held
		if not held:
			weapon.aiming = false
			weapon.set_secondary_spin_held(false)
			weapon.set_secondary_spin_blocked(true)
			if weapon.is_reloading():
				weapon._reload_left = 0.0
		else:
			weapon.set_secondary_spin_blocked(not combat_enabled)
			if raised_from_unarmed and is_instance_valid(weapon._view):
				var raise_base: Vector3 = weapon.data.hip_position if weapon.data != null else weapon._view_base
				weapon._view_base = raise_base + Vector3(0.0, -0.09, 0.06)
				weapon._view.position = weapon._view_base
	if not combat_enabled and is_instance_valid(melee):
		melee.deactivate()
		melee.hide()
	if _shadow_body is ProtagonistBody:
		(_shadow_body as ProtagonistBody).set_armed(held)
	if changed:
		weapon_held_changed.emit(held)


## Dynamically equips a weapon from WeaponCatalog and injects its level multipliers.
## Keeps weapon visibility and trigger gating governed by `combat_enabled`.
func equip_weapon(weapon_id: String, weapon_level: int = -1, aspect_id: String = "", aspect_rank: int = -1) -> bool:
	if not WeaponCatalog.is_valid(weapon_id) or not is_instance_valid(weapon):
		return false
	var resolved_level := weapon_level
	if resolved_level < WeaponCatalog.MIN_LEVEL:
		if MetaProgression != null and MetaProgression.is_weapon_unlocked(weapon_id):
			resolved_level = MetaProgression.get_weapon_level(weapon_id)
		else:
			resolved_level = WeaponCatalog.MIN_LEVEL
	resolved_level = clampi(resolved_level, WeaponCatalog.MIN_LEVEL, WeaponCatalog.MAX_LEVEL)

	var resolved_aspect := aspect_id
	if not WeaponAspectCatalog.belongs_to_weapon(weapon_id, resolved_aspect):
		if MetaProgression != null:
			resolved_aspect = MetaProgression.get_equipped_aspect(weapon_id)
		if not WeaponAspectCatalog.belongs_to_weapon(weapon_id, resolved_aspect):
			resolved_aspect = WeaponAspectCatalog.default_aspect_for_weapon(weapon_id)
	var resolved_aspect_rank := aspect_rank
	if resolved_aspect_rank < WeaponAspectCatalog.MIN_RANK:
		if MetaProgression != null and MetaProgression.is_aspect_unlocked(resolved_aspect):
			resolved_aspect_rank = MetaProgression.get_aspect_rank(resolved_aspect)
		else:
			resolved_aspect_rank = WeaponAspectCatalog.MIN_RANK
	resolved_aspect_rank = WeaponAspectCatalog.MIN_RANK if WeaponAspectCatalog.is_original(resolved_aspect) \
		else clampi(resolved_aspect_rank, WeaponAspectCatalog.MIN_RANK, WeaponAspectCatalog.MAX_RANK)

	var spec := WeaponCatalog.get_spec(weapon_id)
	if spec == null:
		return false
	var mults := WeaponCatalog.level_multipliers(weapon_id, resolved_level)
	var current_matches_id := weapon.data != null and weapon.data.weapon_id == weapon_id and is_instance_valid(weapon._view)
	var same_weapon := _weapon_initialized and equipped_weapon_id == weapon_id and current_matches_id
	var initial_default_view := not _weapon_initialized and weapon_id == WeaponCatalog.DEFAULT_WEAPON_ID and current_matches_id
	if same_weapon and equipped_weapon_level == resolved_level \
			and equipped_aspect_id == resolved_aspect and equipped_aspect_rank == resolved_aspect_rank:
		weapon.ammo_changed.emit(weapon.ammo, weapon.reserve)
		weapon_equipped.emit(equipped_weapon_id, equipped_weapon_level, equipped_aspect_id, equipped_aspect_rank)
		return true

	var swapped_view := false
	if not same_weapon and not initial_default_view:
		_base_weapon_data = _resolve_weapon_data(spec)
		var scaled_data := _apply_weapon_level_to_data(_base_weapon_data, mults)
		weapon._reload_left = 0.0
		weapon._cooldown = 0.0
		weapon._spread = 0.0
		weapon.aiming = false
		weapon.set_secondary_spin_held(false)
		weapon._flash_left = 0.0
		weapon.data = scaled_data
		if is_instance_valid(weapon._view):
			weapon.remove_child(weapon._view)
			weapon._view.queue_free()
		var new_view: Node3D = scaled_data.view_scene.instantiate() if scaled_data.view_scene != null else weapon._placeholder_view()
		weapon.add_child(new_view)
		weapon.bind_view(new_view)
		weapon.sync_audio_and_spring_for_data()
		weapon._spring.reset()
		weapon._view_base = scaled_data.hip_position
		weapon._view.position = weapon._view_base
		swapped_view = true
	else:
		if _base_weapon_data == null or _base_weapon_data.weapon_id != weapon_id:
			_base_weapon_data = weapon.data.duplicate() as WeaponData
		if not initial_default_view or resolved_level != WeaponCatalog.MIN_LEVEL:
			weapon.data = _apply_weapon_level_to_data(_base_weapon_data, mults)

	var level_changed := not _weapon_initialized or equipped_weapon_level != resolved_level
	equipped_weapon_id = weapon_id
	equipped_weapon_level = resolved_level
	equipped_aspect_id = resolved_aspect
	equipped_aspect_rank = resolved_aspect_rank
	equipped_weapon_multipliers = mults.duplicate()
	_weapon_initialized = true

	weapon.set_meta(&"weapon_id", weapon_id)
	weapon.set_meta(&"weapon_level", resolved_level)
	weapon.set_meta(&"aspect_id", resolved_aspect)
	weapon.set_meta(&"aspect_rank", resolved_aspect_rank)
	weapon.set_meta(&"weapon_level_multipliers", equipped_weapon_multipliers.duplicate())
	weapon.weapon_level = WeaponCatalog.MIN_LEVEL
	var runtime_specials: Dictionary = {}
	var special_key := str(mults.get("special_stat_key", ""))
	if special_key == "ads_crit_mul" or special_key == "beam_heat_mul":
		runtime_specials[special_key] = float(mults.get("special_stat_value", 1.0))
	weapon.set_runtime_special_multipliers(runtime_specials)

	if swapped_view or (level_changed and (not initial_default_view or resolved_level != WeaponCatalog.MIN_LEVEL)):
		weapon.ammo = weapon.magazine_capacity()
		weapon.reserve = weapon.data.reserve_ammo
		weapon.ammo_changed.emit(weapon.ammo, weapon.reserve)
	_sync_weapon_hammers()
	_sync_weapon_boon_accent()
	weapon.set_aspect(resolved_aspect, resolved_aspect_rank)
	weapon.visible = _weapon_held
	weapon.trigger_enabled = combat_enabled and _weapon_held
	weapon_equipped.emit(equipped_weapon_id, equipped_weapon_level, equipped_aspect_id, equipped_aspect_rank)
	return true


func set_active_hammers(ids: Array[String]) -> void:
	var clean := WeaponHammerCatalog.sanitize_for_weapon(equipped_weapon_id, ids)
	active_hammers.assign(clean)
	_sync_weapon_hammers()


func get_active_hammers() -> Array[String]:
	if is_instance_valid(weapon):
		return weapon.get_active_hammers()
	return active_hammers.duplicate()


func has_hammer(id: String) -> bool:
	if is_instance_valid(weapon):
		return weapon.has_hammer(id)
	return active_hammers.has(id)


func _sync_weapon_hammers() -> void:
	var clean := WeaponHammerCatalog.sanitize_for_weapon(equipped_weapon_id, active_hammers)
	active_hammers.assign(clean)
	if is_instance_valid(weapon):
		weapon.set_active_hammers(clean)


func _apply_weapon_level_to_data(base_data: WeaponData, mults: Dictionary) -> WeaponData:
	var scaled := base_data.duplicate() as WeaponData
	var damage_mul := float(mults.get("damage_mul", 1.0))
	var fire_rate_mul := maxf(float(mults.get("fire_rate_mul", 1.0)), 0.001)
	var magazine_mul := float(mults.get("magazine_mul", 1.0))
	scaled.damage = base_data.damage * damage_mul
	scaled.beam_dps = base_data.beam_dps * damage_mul
	scaled.fire_interval = base_data.fire_interval / fire_rate_mul
	scaled.fan_fire_interval = base_data.fan_fire_interval / fire_rate_mul
	scaled.magazine_size = maxi(1, ceili(float(base_data.magazine_size) * magazine_mul))
	var special_key := str(mults.get("special_stat_key", ""))
	var special_val := float(mults.get("special_stat_value", 1.0))
	match special_key:
		"fan_spread_mul":
			scaled.fan_spread_per_shot = base_data.fan_spread_per_shot * special_val
			scaled.fan_max_spread = base_data.fan_max_spread * special_val
		"pellet_spread_mul":
			scaled.hip_spread = base_data.hip_spread * special_val
			scaled.ads_spread = base_data.ads_spread * special_val
		"spin_up_mul":
			scaled.spin_up_time = base_data.spin_up_time * special_val
	return scaled


func _resolve_weapon_data(spec: WeaponCatalog.WeaponSpec) -> WeaponData:
	var resolved: WeaponData = null
	if not spec.data_path.is_empty() and ResourceLoader.exists(spec.data_path):
		var loaded := load(spec.data_path) as WeaponData
		if loaded != null:
			resolved = loaded.duplicate() as WeaponData
	if resolved == null:
		resolved = WeaponData.new()
	if resolved.weapon_id != spec.id:
		resolved.weapon_id = spec.id
	if resolved.display_name.is_empty():
		resolved.display_name = spec.display_name
	if resolved.view_scene == null:
		var view_path := WeaponCatalog.view_scene_path(spec.id)
		if not view_path.is_empty() and ResourceLoader.exists(view_path):
			resolved.view_scene = load(view_path) as PackedScene
	return resolved


func _on_boon_loadout_changed(_cards: Array[BoonData]) -> void:
	_sync_weapon_boon_accent()


func _sync_weapon_boon_accent() -> void:
	if weapon == null or boons == null:
		return
	var gun_card: BoonData = boons.slots[BoonData.Slot.GUN].data
	var active := gun_card != null
	var color := BoonIdentity.accent(gun_card) if active else Color.BLACK
	for child in weapon.get_children():
		if child.has_method("set_boon_accent"):
			child.set_boon_accent(color, active)


## Read-only dash state for the HUD.
func dash_charges() -> int:
	return dash.charges()


func dash_max_charges() -> int:
	return dash.max_charges


func dash_recharge_fraction() -> float:
	return dash.recharge_fraction()


func is_aiming() -> bool:
	return weapon.aiming


## Eye position and facing direction, for systems that need to know what the
## player can see (e.g. the reinforcement spawn check).
func eye_position() -> Vector3:
	return _camera.global_position


func view_forward() -> Vector3:
	return -_camera.global_basis.z


## Applied by the settings menu. Only mouse look changes; `aim_at()` and the
## bots keep their fixed behaviour.
func set_look_sensitivity(base: float, ads_scale: float) -> void:
	mouse_sensitivity = maxf(base, 0.0)
	ads_sensitivity = maxf(ads_scale, 0.0)


## Turns to look at `point` in world space, the way moving the mouse would.
## For bots and replays; a person uses the mouse.
func aim_at(point: Vector3) -> void:
	var to := point - _camera.global_position
	rotation.y = atan2(-to.x, -to.z)
	_pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), deg_to_rad(-89.0), deg_to_rad(89.0))
	_apply_look()


func _apply_look() -> void:
	_head.rotation.x = _pitch + deg_to_rad(_visual_kick.x)
	_head.rotation.y = deg_to_rad(_visual_kick.y)


func apply_look_delta(relative: Vector2) -> void:
	# Sensitivity tracks the actual interpolated ADS field of view.
	var look := mouse_sensitivity
	if weapon.aiming:
		look *= ads_sensitivity * _camera.fov / base_fov
	rotate_y(-relative.x * look)
	_pitch = clampf(_pitch - relative.y * look, deg_to_rad(-89.0), deg_to_rad(89.0))


func _unhandled_input(event: InputEvent) -> void:
	if cinematic_locked or health.is_dead():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		apply_look_delta(event.relative)
	elif event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("fire") and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_tick_fall_recover_lock(delta)
	if health.is_dead() or cinematic_locked:
		return
	# The dash owns the whole velocity while it lasts, gravity and jump included,
	# so a pitched dash is a straight line. Its last step still moves at dash
	# speed; only then is the walk speed handed back, so the dash neither ends a
	# frame short nor leaves a 27 m/s slide behind. The vertical is zeroed on the
	# hand-back so a rising dash does not fling the player past its end point.
	var dashing := _dash_left > 0.0
	var water_motion := Vector4.ZERO
	if not dashing and (is_on_floor() or current_trapped) and realm_effects.ground_current.is_valid():
		water_motion = realm_effects.ground_current.call(global_position)
	current_trapped = water_motion.w > 0.0
	if current_trapped:
		_lunge_left = 0.0
		_external_impulse_left = 0.0
	var lunging := not dashing and _lunge_left > 0.0
	if dashing:
		_dash_left = maxf(_dash_left - delta, 0.0)
		velocity = _dash_velocity
	else:
		if not is_on_floor():
			velocity.y -= gravity * delta
		elif not current_trapped and not is_fall_recover_locked() and Input.is_action_just_pressed("jump"):
			velocity.y = jump_velocity * realm_effects.jump_multiplier

	# A dash drops the sights for its duration: holding aim through it does not
	# keep the player scoped mid-dash. Reloading is left alone.
	var aiming := combat_enabled and _weapon_held and Input.is_action_pressed("aim") and not weapon.is_reloading() \
		and not dashing
	weapon.aiming = aiming
	weapon.set_secondary_spin_blocked(not combat_enabled or not _weapon_held or dashing)
	var input := movement_input()
	var direction := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	var speed := jog_speed * stats.get_value(Stats.MOVE_SPEED) * stasis_multiplier() * realm_effects.move_multiplier \
		* weapon.get_move_speed_scale()
	var accel := ground_accel if is_on_floor() else air_accel
	if not dashing:
		var current := Vector3(water_motion.x, 0.0, water_motion.z)
		var target_velocity := Vector3.ZERO if current_trapped else direction * speed
		if not lunging and velocity.y <= 0.0:
			target_velocity += current
		var acceleration := accel * maxf(speed, current.length()) * delta
		velocity.x = move_toward(velocity.x, target_velocity.x, acceleration)
		velocity.z = move_toward(velocity.z, target_velocity.z, acceleration)
		# A melee swing carries the player: the step overrides the walked velocity
		# for its short duration, so the distance is exactly `speed * duration`
		# instead of building up frame by frame.
		if lunging:
			var fraction := minf(delta, _lunge_left) / delta
			_lunge_left = maxf(_lunge_left - delta, 0.0)
			velocity.x = _lunge.x * fraction
			velocity.z = _lunge.z * fraction
	if _external_impulse_left > 0.0:
		var impulse_fraction := minf(delta, _external_impulse_left) / maxf(delta, 0.0001)
		_external_impulse_left = maxf(0.0, _external_impulse_left - delta)
		velocity.x = _external_impulse.x * impulse_fraction
		velocity.z = _external_impulse.z * impulse_fraction
		if _external_impulse.y > 0.0:
			velocity.y = maxf(velocity.y, _external_impulse.y * impulse_fraction)
	move_and_slide()
	if lunging and _lunge_left <= 0.0:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	if dashing and _dash_left <= 0.0:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
		velocity.y = 0.0
	weapon.moving = Vector2(velocity.x, velocity.z).length() > 0.5
	weapon.airborne = not is_on_floor()


func set_realm_effect(source: StringName, data: Dictionary) -> void:
	if realm_effects != null:
		realm_effects.set_effect(source, data)


func clear_realm_effect(source: StringName) -> void:
	if realm_effects != null:
		realm_effects.clear_effect(source)


func is_controls_inverted() -> bool:
	return realm_effects != null and realm_effects.invert_controls


func panic_remaining() -> float:
	return realm_effects.panic_remaining() if realm_effects != null else 0.0


func is_lethargic() -> bool:
	return realm_effects != null and realm_effects.lethargy_active


func lethargy_remaining() -> float:
	return realm_effects.lethargy_remaining() if realm_effects != null else 0.0


func movement_input() -> Vector2:
	if cinematic_locked or health.is_dead() or is_fall_recover_locked():
		return Vector2.ZERO
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return -input if is_controls_inverted() else input


func _on_realm_effects_changed() -> void:
	var panicked := is_controls_inverted()
	if panicked and not _was_panicked and health != null and not health.is_dead():
		add_view_shake(0.9, 0.035, 0.24)
	_was_panicked = panicked


func cancel_forced_movement() -> void:
	_dash_left = 0.0
	_lunge_left = 0.0
	if is_instance_valid(dash):
		dash.cancel()

## 被坠落边界送回实地时 settle=true，给 0.9 秒站稳锁定；
## 剧情/测试里直接调用它做位置复位时不锁定操作。
func recover_from_fall(point: Vector3, settle := false) -> void:
	cancel_forced_movement()
	current_trapped = false
	_external_impulse = Vector3.ZERO
	_external_impulse_left = 0.0
	velocity = Vector3.ZERO
	global_position = point
	_fall_recover_lock = FALL_RECOVER_SETTLE if settle else 0.0
	reset_physics_interpolation()


func is_fall_recover_locked() -> bool:
	return _fall_recover_lock > 0.0


func _tick_fall_recover_lock(delta: float) -> void:
	if _fall_recover_lock <= 0.0:
		return
	_fall_recover_lock = maxf(0.0, _fall_recover_lock - delta)
	# 松开方向键（且未按跳跃）即恢复操作，不额外拖延手感。
	if _fall_recover_lock > 0.0 and not Input.is_action_pressed("jump") \
			and Input.get_vector("move_left", "move_right", "move_forward", "move_back").length_squared() < 0.0001:
		_fall_recover_lock = 0.0


func apply_external_impulse(direction: Vector3, speed: float, duration: float) -> void:
	if health.is_dead() or direction.length_squared() < 0.0001:
		return
	cancel_forced_movement()
	_external_impulse = direction.normalized() * maxf(speed, 0.0)
	_external_impulse_left = clampf(duration, 0.0, 2.0)


func _process(delta: float) -> void:
	# ADS is owned by Weapon; dash adds only a temporary widening.
	var target_fov := weapon.fov_for(base_fov) + dash.fov_offset()
	_camera.fov = lerpf(_camera.fov, target_fov, minf(fov_lerp_speed * delta, 1.0))
	_kick_left = maxf(_kick_left - delta, 0.0)
	var recovery := _kick_left / maxf(weapon.data.camera_return_time, 0.001)
	# Subtle 10% underdamped settle dip at tail of recovery gives recoil heavy weight.
	var settle_curve := recovery * recovery - 0.10 * sin(PI * recovery) * (1.0 - recovery) if recovery > 0.0 else 0.0
	_visual_kick = _kick_origin * settle_curve
	_apply_look()
	if current_trapped or _current_sink > 0.0:
		var depth := CURRENT_SINK_DEPTH if current_trapped else 0.0
		var rate := CURRENT_SINK_SPEED if current_trapped else CURRENT_RISE_SPEED
		_current_sink = move_toward(_current_sink, depth, rate * delta)
		# The rig moves the weapon, hands and shared eye together.
		_shadow_body.position.y = -_current_sink
	_update_view_camera(delta)


## The manual share goes straight into the aim, so the player has to pull the
## mouse down to fight the climb; the rest is a kick that settles by itself.
func _on_weapon_recoil(pitch: float, yaw: float, manual: float) -> void:
	var scale := clampf(stats.get_value(Stats.RECOIL_SCALE), 0.1, 2.0) if stats != null else 1.0
	var scaled_pitch := pitch * scale
	var scaled_yaw := yaw * scale
	_pitch = clampf(_pitch + deg_to_rad(scaled_pitch * manual), deg_to_rad(-89.0), deg_to_rad(89.0))
	rotate_y(deg_to_rad(-scaled_yaw * manual))
	_visual_kick += Vector2(scaled_pitch, -scaled_yaw) * (1.0 - manual)
	_kick_origin = _visual_kick
	_kick_left = weapon.data.camera_return_time


## One camera shake and FOV punch (both already scaled by the caller). A new
## kick takes over only if it is stronger than what is left of the last, so a
## burst shudders instead of piling up. Public because getting hurt flinches
## the view through the same path.
func add_view_shake(
	degrees: float,
	fov_punch: float,
	duration: float,
	unscaled := false,
	punch_duration := -1.0
) -> void:
	var left_fraction := _shake_left / maxf(_shake_total, 0.001)
	if degrees >= _shake_degrees * left_fraction * left_fraction:
		_shake_degrees = degrees
		_shake_left = duration
		_shake_total = duration
		_shake_unscaled = unscaled
		_shake_phase = Vector3(_feel_rng.randf() * TAU, _feel_rng.randf() * TAU, _feel_rng.randf() * TAU)
	var punch_fraction := _punch_left / maxf(_punch_total, 0.001)
	var clamped_punch := clampf(fov_punch, -0.22, 0.28)
	var resolved_punch_dur := punch_duration if punch_duration > 0.0 else duration
	if absf(clamped_punch) >= absf(_punch * punch_fraction * punch_fraction):
		_punch = clamped_punch
		_punch_left = resolved_punch_dur
		_punch_total = resolved_punch_dur
		_punch_unscaled = unscaled


## A shot's camera shake, straight from the weapon.
func _on_weapon_shake(degrees: float, fov_punch: float, duration: float) -> void:
	add_view_shake(degrees, fov_punch, duration)


## Directional roll pulse on the rendering camera only (never tilts aim ray).
func _on_weapon_roll_kick(degrees: float) -> void:
	var scale := 0.35 if reduced_motion else 1.0
	_cam_roll_vel = clampf(_cam_roll_vel + degrees * 28.0 * scale, -42.0, 42.0)


## Taking damage knocks the rendering camera only: `$Head/Camera3D` stays where
## the player aims, so rays, melee and the fixture replay do not move.
func _on_hurt(dealt: float, part: Hitbox.BodyPart, source: Node) -> void:
	# Armor resists the existing hurt flinch; Health/HUD still report damage.
	if stats.get_value(Stats.ARMOR) > 0.0:
		return
	var max_health := maxf(health.max_health, 1.0)
	var motion_scale := 0.45 if reduced_motion else 1.0
	add_view_shake(clampf(HURT_SHAKE_BASE + HURT_SHAKE_PER_HP * dealt / max_health,
		HURT_SHAKE_BASE, HURT_SHAKE_MAX) * motion_scale, 0.0, HURT_SHAKE_DURATION)
	_apply_hurt_camera_kick(dealt, part, source)


func _apply_hurt_camera_kick(dealt: float, part: Hitbox.BodyPart, source: Node) -> void:
	var max_health := maxf(health.max_health, 1.0)
	var severity := clampf(dealt / (max_health * 0.28), 0.0, 1.0)
	var head_mul := 1.25 if part == Hitbox.BodyPart.HEAD else 1.0
	var motion_mul := 0.35 if reduced_motion else 1.0
	var roll_deg := lerpf(HURT_ROLL_MIN_DEG, HURT_ROLL_MAX_DEG, severity) * head_mul * motion_mul
	var pitch_deg := lerpf(HURT_PITCH_MIN_DEG, HURT_PITCH_MAX_DEG, severity) * head_mul * motion_mul
	var roll_sign := _hurt_roll_alt
	var pitch_sign := 1.0
	if source is Node3D and is_instance_valid(source):
		var to_src := ((source as Node3D).global_position - global_position) * Vector3(1.0, 0.0, 1.0)
		if to_src.length_squared() > 0.001:
			var dir := to_src.normalized()
			var fwd := (-global_basis.z * Vector3(1.0, 0.0, 1.0)).normalized()
			var right := (global_basis.x * Vector3(1.0, 0.0, 1.0)).normalized()
			var side := dir.dot(right)
			var front := dir.dot(fwd)
			# Hit from left (side < 0) rolls camera right (-Z); hit from right rolls left (+Z).
			if absf(side) > 0.12:
				roll_sign = 1.0 if side > 0.0 else -1.0
			else:
				_hurt_roll_alt = -_hurt_roll_alt
				roll_sign = _hurt_roll_alt
				roll_deg *= 0.65
			# Backstab jolts nose downward (-pitch); frontal hit snaps head back (+pitch).
			pitch_sign = -1.0 if front < -0.25 else 1.0
	else:
		_hurt_roll_alt = -_hurt_roll_alt
		roll_sign = _hurt_roll_alt
		roll_deg *= 0.70
	_hurt_kick_peak = Vector3(pitch_deg * pitch_sign, 0.0, roll_deg * roll_sign)
	_hurt_kick_total = HURT_KICK_DURATION
	_hurt_kick_left = HURT_KICK_DURATION


func hurt_kick_euler() -> Vector3:
	if _hurt_kick_left <= 0.0:
		return Vector3.ZERO
	var frac := clampf(_hurt_kick_left / maxf(_hurt_kick_total, 0.001), 0.0, 1.0)
	return _hurt_kick_peak * (frac * frac)


## Poses the rendering camera: shake rotation on its local transform and the FOV
## punch on top of the aimed field of view. Settles back to exactly identity.
func _update_view_camera(delta: float) -> void:
	var unscaled_dt := clampf(delta / Engine.time_scale, 0.0, 0.05) if Engine.time_scale > 0.0001 else 0.0
	var shake_dt := unscaled_dt if _shake_unscaled else delta
	var punch_dt := unscaled_dt if _punch_unscaled else delta
	var rotation_shake := Vector3.ZERO
	if _shake_left > 0.0:
		_shake_left = maxf(_shake_left - shake_dt, 0.0)
		_shake_time += shake_dt
		var fade := clampf(_shake_left / maxf(_shake_total, 0.001), 0.0, 1.0)
		var amp := _shake_degrees * fade * fade
		rotation_shake = Vector3(
			sin(_shake_time * 61.0 + _shake_phase.x) * amp,
			sin(_shake_time * 47.0 + _shake_phase.y) * amp * 0.6,
			sin(_shake_time * 38.0 + _shake_phase.z) * amp * 0.9)
		if _shake_left == 0.0:
			_shake_unscaled = false
	if absf(_cam_roll) > 0.002 or absf(_cam_roll_vel) > 0.04:
		var rem := minf(delta, 0.05)
		while rem > 0.0:
			var step := minf(rem, 0.008333)
			_cam_roll_vel += (-620.0 * _cam_roll - 44.0 * _cam_roll_vel) * step
			_cam_roll = clampf(_cam_roll + _cam_roll_vel * step, -3.5, 3.5)
			rem -= step
		if absf(_cam_roll) <= 0.002 and absf(_cam_roll_vel) <= 0.04:
			_cam_roll = 0.0
			_cam_roll_vel = 0.0
	else:
		_cam_roll = 0.0
		_cam_roll_vel = 0.0
	var kick_deg := Vector3.ZERO
	if _hurt_kick_left > 0.0:
		_hurt_kick_left = maxf(_hurt_kick_left - delta, 0.0)
		kick_deg = hurt_kick_euler()
		if _hurt_kick_left == 0.0:
			_hurt_kick_peak = Vector3.ZERO
	var total_rot := rotation_shake + kick_deg + Vector3(0.0, 0.0, _cam_roll)
	view_camera.transform = Transform3D(Basis.from_euler(Vector3(
		deg_to_rad(total_rot.x), deg_to_rad(total_rot.y), deg_to_rad(total_rot.z))), Vector3.ZERO)
	var punch := 0.0
	if _punch_left > 0.0:
		_punch_left = maxf(_punch_left - punch_dt, 0.0)
		var fade := clampf(_punch_left / maxf(_punch_total, 0.001), 0.0, 1.0)
		if _punch_unscaled:
			# Hold cinematic FOV inhale through freeze + slow-mo drag, then rebound cleanly on release.
			var p := 1.0 - fade
			var envelope := lerpf(1.0, 0.78, p / 0.62) if p < 0.62 else 0.78 * pow(1.0 - (p - 0.62) / 0.38, 1.85)
			punch = _punch * envelope
		else:
			punch = _punch * fade * fade
		if _punch_left == 0.0:
			_punch = 0.0
			_punch_unscaled = false
	view_camera.fov = _camera.fov * clampf(1.0 + punch, 0.75, 1.35)


## True while the rendering camera is off the aim camera. For tests.
func view_is_shaking() -> bool:
	return _shake_left > 0.0 or _punch_left > 0.0 or _hurt_kick_left > 0.0 or not is_zero_approx(_cam_roll)


func _on_died(_source: Node) -> void:
	current_trapped = false
	_was_panicked = false
	velocity = Vector3.ZERO
	_shake_left = 0.0
	_shake_unscaled = false
	_cam_roll = 0.0
	_cam_roll_vel = 0.0
	_hurt_kick_left = 0.0
	_hurt_kick_peak = Vector3.ZERO
	_punch = 0.0
	_punch_left = 0.0
	_punch_unscaled = false
	if is_instance_valid(view_camera) and is_instance_valid(_camera):
		view_camera.transform = Transform3D.IDENTITY
		view_camera.fov = _camera.fov
	cancel_forced_movement()
	set_cinematic_locked(true)
	melee.deactivate()
	melee.hide()
	dash.cancel()
	dash.set_physics_process(false)
	shield.cancel()
	shield.set_process(false)
	combat_traits.clear()
	combat_traits.set_process(false)
	weapon.deactivate()
	weapon.hide()
	Events.player_died.emit()


## Melee swings are short hops, so they go in as a fixed push rather than as an
## impulse the movement code would damp away.
func _on_melee_lunge(direction: Vector3, speed: float, duration: float) -> void:
	_lunge = Vector3(direction.x, 0.0, direction.z).normalized() * speed
	_lunge_left = duration


func _on_dash(direction: Vector3, speed: float, duration: float) -> void:
	_dash_velocity = direction.normalized() * speed
	_dash_left = duration
	if realm_effects != null:
		realm_effects.break_dash_effects()
	if is_instance_valid(weapon) and is_instance_valid(weapon.ballistic_hammers):
		weapon.ballistic_hammers.on_dash_started()


func _on_melee_hit_landed(_headshot: bool, _killed: bool) -> void:
	if is_instance_valid(weapon) and is_instance_valid(weapon.ballistic_hammers):
		weapon.ballistic_hammers.on_blade_hit()


func _on_blade_parried(_point: Vector3) -> void:
	if is_instance_valid(weapon) and is_instance_valid(weapon.ballistic_hammers):
		weapon.ballistic_hammers.on_blade_parry()


func _exit_tree() -> void:
	if Events.blade_parried.is_connected(_on_blade_parried):
		Events.blade_parried.disconnect(_on_blade_parried)


## The pistol yields space to the blade without leaving the hand.
func _on_melee_swing_started(_index: int, _step: int) -> void:
	weapon.set_melee_active(true)


func _on_melee_swing_finished() -> void:
	weapon.set_melee_active(false)
