class_name Health
extends Node
## Hit points with body-part multipliers. Hitboxes forward hits here.
## Adapted from origin/sheji/systems/damageable.gd with GameState, money,
## respawn and HUD lookups removed: owners react to the signals instead.

signal damaged(amount: float, body_part: Hitbox.BodyPart, source: Node)
signal died(source: Node)
## A lethal hit was intercepted by `lethal_guard` and restored HP instead of killing.
signal death_prevented(restored: float, context: Dictionary)
signal blocked(amount: float, source: Node)
signal parried(amount: float, source: Node)
signal shield_changed(amount: float)
## Runs after the outermost damage/death and blocked callbacks have completed.
signal damage_resolved
## Mutable pre-HP context and complete post-HP result.
signal before_damage(context: Dictionary)
signal after_damage(context: Dictionary)

const DEFAULT_HEADSHOT_MULTIPLIER := 1.5
const DEFAULT_PLAYER_HURT_GRACE_SECONDS := 0.40
const DEFAULT_UNBUFFERED_HURT_GRACE_SECONDS := 0.25
const HURT_GRACE_MIN_DAMAGE := 5.0
const HURT_GRACE_EXEMPT_TAGS: Array[StringName] = [&"sloth_resin", &"sorrow_whirlpool_core", &"lava"]
const OSP_HEALTHY_RATIO := 0.55
const OSP_SURVIVE_FLOOR_RATIO := 0.12

@export var max_health := 100.0
@export var headshot_multiplier := DEFAULT_HEADSHOT_MULTIPLIER
@export var limb_multiplier := 0.6
## 0 = player, 1 = enemy. Damage from the same team is ignored.
@export var team := 1
## Optional. When set, max_health follows Stats.MAX_HEALTH.
@export var stats: Stats
## Optional enemy/intrinsic barrier. Existing actors keep zero capacity/recovery.
@export var max_shield := 0.0
@export var shield_regeneration_rate := 0.0
@export var shield_regeneration_delay := 3.0
## Uniform healing multiplier applied to all in-run healing (Slumber shard,
## shop heal pedestal, sanctuary rest altar, boon heals). Does not affect
## death-defiance / keepsake revive HP resets, which assign `health` directly.
@export var healing_multiplier := 1.0
## Post-hit i-frame window preventing same-frame multi-pellet / overlapping wave
## instakills. Negative = auto (0.40s for player team == 0, 0.0 for enemies).
@export var hurt_grace_seconds := -1.0
## Healthy-HP One-Shot Protection for player (team == 0).
@export var osp_enabled := true

var shield_points := 0.0
var _last_stats_max_shield := 0.0
var _shield_recovery_left := 0.0
var _shield_regen_blockers: Dictionary = {}
var shield_regeneration_blocked: bool:
	get:
		return not _shield_regen_blockers.is_empty()

var health := 0.0
## Temporary invulnerability granted by a component such as PlayerShield.
var invulnerable := false
## Dash immunity. Kept apart from `invulnerable` because PlayerShield rewrites
## that flag every frame and would otherwise erase a dash's protection.
var dash_invulnerable := false
## Post-revival invulnerability (e.g. R3-A Defiance 1.5s). Kept separate from
## `invulnerable` and `dash_invulnerable` so shield/dash frames cannot clear it.
var revival_invulnerable := false
var _revival_invulnerable_left := 0.0
## Post-hit hurt grace (i-frames) for player. Kept independent from shield, dash
## and revival invulnerability so none can overwrite or clear each other.
var hurt_invulnerable := false
var _hurt_grace_left := 0.0
var parrying := false
## Optional component hook: consumes already-scaled damage and returns the rest.
## Health retains team filtering, other immunities, hit points and death order.
var damage_absorber: Callable
var boon_absorber: Callable
## Sorrow deprivation removes ordinary reduction, shield and damage deferral.
## A core fragment is a separate source, never restores those mechanisms.
var unbuffered := false
var fragment_absorber: Callable
## Returns restored HP only after every absorber has resolved a lethal hit.
## Environmental penalties (e.g. an abyss fall) still ask this for the player,
## while `environmental_fatal` and enemies deliberately bypass it.
var lethal_guard: Callable
var last_damage_context: Dictionary = {}
var _damage_resolution_depth := 0


func _ready() -> void:
	if stats != null:
		max_health = stats.get_value(Stats.MAX_HEALTH)
		_last_stats_max_shield = maxf(stats.get_value(Stats.MAX_SHIELD), 0.0)
		max_shield = _last_stats_max_shield
		shield_regeneration_rate = maxf(stats.get_value(Stats.SHIELD_REGEN_RATE), 0.0)
		shield_regeneration_delay = maxf(stats.get_value(Stats.SHIELD_REGEN_DELAY), 0.0)
		stats.changed.connect(_on_stats_changed)
	health = max_health
	if stats != null:
		shield_points = max_shield


func is_dead() -> bool:
	return health <= 0.0


## Returns the damage actually dealt. `source` is the attacker's Health owner
## or any node with a `team` property; null means environmental damage.
func apply_damage(amount: float, body_part: Hitbox.BodyPart, source: Node = null, context: Dictionary = {}) -> float:
	if is_dead():
		return 0.0
	if context.get("environmental_fatal", false):
		return _environmental_fatal(source, context)
	if context.get("environmental_penalty", false):
		return _environmental_hit(amount, source, context)
	if not is_instance_valid(source):
		source = null
	if source != null and "team" in source and source.team == team and not context.get("allow_friendly_fire", false):
		return 0.0
	if parrying and source != null:
		parried.emit(amount, source)
		return 0.0
	var blocked_by_hurt_grace := hurt_invulnerable and not bool(context.get("true_damage", false)) and not bool(context.get("ignore_hurt_grace", false))
	if (invulnerable and not unbuffered) or (dash_invulnerable and not context.get("ignore_dash_immunity", false)) or revival_invulnerable or blocked_by_hurt_grace:
		blocked.emit(amount, source)
		return 0.0

	var dealt := amount
	if body_part == Hitbox.BodyPart.HEAD and not context.get("true_damage", false):
		if team != 0:
			if context.has("weakpoint_multiplier") and headshot_multiplier > 1.0:
				var enemy_scale := headshot_multiplier / DEFAULT_HEADSHOT_MULTIPLIER
				var wp_mult := maxf(1.0, float(context["weakpoint_multiplier"]) * enemy_scale)
				dealt *= wp_mult
			else:
				dealt *= headshot_multiplier
	elif body_part == Hitbox.BodyPart.LIMB and not context.get("true_damage", false):
		dealt *= limb_multiplier

	var ctx := context.duplicate()
	ctx.merge({"source": source, "target": get_parent(), "health": self,
		"damage": dealt, "dealt": 0.0, "body_part": body_part,
		"cancelled": false, "proc_depth": 0, "tag": &"direct"}, false)
	ctx.merge({"source": source, "target": get_parent(), "health": self, "body_part": body_part, "dealt": 0.0}, true)
	# Damage is post-body-part at this interception boundary.
	ctx.damage = dealt
	ctx["unbuffered"] = unbuffered
	var absorbed := 0.0
	# The hook can emit feedback signals whose callbacks apply another hit.
	# Delay completion until every nested hit and this hit's overflow resolve.
	_damage_resolution_depth += 1
	before_damage.emit(ctx)
	dealt = 0.0 if ctx.cancelled else maxf(float(ctx.damage), 0.0)
	if dealt > 0.0 and stats != null and not unbuffered and not ctx.get("true_damage", false) and not ctx.get("skip_damage_multiplier", false):
		var dr := Stats.armor_damage_reduction(stats.get_value(Stats.ARMOR))
		if dr > 0.0:
			dealt *= (1.0 - dr)
			ctx["armor_reduction"] = dr
			ctx.damage = dealt
	if dealt > 0.0 and damage_absorber.is_valid() and not unbuffered and not ctx.get("true_damage", false):
		var remainder := clampf(float(damage_absorber.call(dealt)), 0.0, dealt)
		absorbed = dealt - remainder
		dealt = remainder
	if dealt > 0.0 and shield_points > 0.0 and not unbuffered and not ctx.get("true_damage", false) and not ctx.get("ignore_crystal_shield", false):
		var shield_mult := maxf(float(ctx.get("shield_multiplier", 1.0)), 1.0)
		var caught := minf(dealt * shield_mult, shield_points)
		shield_points -= caught
		dealt = maxf(0.0, dealt - caught / shield_mult)
		absorbed += caught
		shield_changed.emit(shield_points)
	if dealt > 0.0 and boon_absorber.is_valid() and not unbuffered and not ctx.get("true_damage", false):
		var remainder := clampf(float(boon_absorber.call(dealt)), 0.0, dealt)
		absorbed += dealt - remainder
		dealt = remainder
	if dealt > 0.0 and fragment_absorber.is_valid() and not ctx.get("true_damage", false):
		var remainder := clampf(float(fragment_absorber.call(dealt)), 0.0, dealt)
		absorbed += dealt - remainder
		dealt = remainder
	var osp_triggered := false
	if team == 0 and osp_enabled and dealt > 0.0 and max_health > 0.0 \
			and not ctx.get("true_damage", false) and not ctx.get("bypass_osp", false) \
			and health + 1e-4 >= max_health * OSP_HEALTHY_RATIO:
		var survive_floor := maxf(1.0, max_health * OSP_SURVIVE_FLOOR_RATIO)
		if health > survive_floor and dealt > health - survive_floor:
			var clamped_dealt := maxf(0.0, health - survive_floor)
			ctx["osp_triggered"] = true
			ctx["osp_prevented"] = dealt - clamped_dealt
			dealt = clamped_dealt
			ctx.damage = dealt
			osp_triggered = true
	ctx.dealt = minf(dealt, health)
	ctx.absorbed = absorbed
	ctx.resolved_damage = ctx.dealt + absorbed
	var restored := 0.0
	if dealt >= health and dealt > 0.0 and lethal_guard.is_valid():
		restored = clampf(float(lethal_guard.call(ctx)),0.0,max_health)
		if restored > 0.0:
			ctx.death_prevented = true
			ctx.restored_health = restored
	if ctx.resolved_damage > 0.0:
		_shield_recovery_left = shield_regeneration_delay
	last_damage_context = ctx
	# Resolve the overflow before signals can release a counter or reenter Health.
	if dealt > 0.0:
		health = maxf(health - dealt, 0.0)
		if restored > 0.0:
			health = restored
		elif not is_dead() and not ctx.get("true_damage", false) \
				and not ctx.get("ignore_hurt_grace", false) and not ctx.get("no_hurt_grace", false):
			var grace := effective_hurt_grace_seconds()
			var tag_name := StringName(ctx.get("tag", &"direct"))
			if grace > 0.0 and (osp_triggered or (dealt >= HURT_GRACE_MIN_DAMAGE and not HURT_GRACE_EXEMPT_TAGS.has(tag_name))):
				grant_hurt_grace(grace)
				ctx["hurt_grace_granted"] = grace
		damaged.emit(dealt, body_part, source)
		if is_dead():
			clear_hurt_grace()
			died.emit(source)
		if restored > 0.0:
			death_prevented.emit(restored, ctx)
	if absorbed > 0.0:
		blocked.emit(absorbed, source)
	ctx.killed = is_dead()
	after_damage.emit(ctx)
	_damage_resolution_depth -= 1
	if _damage_resolution_depth == 0:
		damage_resolved.emit()
	return float(ctx.dealt)


func _on_stats_changed() -> void:
	# Raising max health heals by the same amount, so a health buff is felt at once.
	var new_max := stats.get_value(Stats.MAX_HEALTH)
	health = clampf(health + new_max - max_health, 0.0, new_max)
	max_health = new_max
	var new_stats_max_shield := maxf(stats.get_value(Stats.MAX_SHIELD), 0.0)
	var shield_delta := new_stats_max_shield - _last_stats_max_shield
	shield_regeneration_rate = maxf(stats.get_value(Stats.SHIELD_REGEN_RATE), 0.0)
	shield_regeneration_delay = maxf(stats.get_value(Stats.SHIELD_REGEN_DELAY), 0.0)
	if not is_equal_approx(shield_delta, 0.0):
		_last_stats_max_shield = new_stats_max_shield
		max_shield = maxf(max_shield + shield_delta, 0.0)
		var prev_shield := shield_points
		if shield_delta > 0.0:
			shield_points = minf(shield_points + shield_delta, max_shield)
		else:
			shield_points = minf(shield_points, max_shield)
		if not is_equal_approx(shield_points, prev_shield):
			shield_changed.emit(shield_points)


func heal(amount: float) -> float:
	if is_dead() or amount <= 0.0:
		return 0.0
	var effective := amount * clampf(healing_multiplier, 0.0, 10.0)
	if effective <= 0.0:
		return 0.0
	var before := health
	health = minf(max_health, health + effective)
	return health - before


## Deals fixed true damage that bypasses shields, absorbers, invulnerability,
## and damage multipliers, and can kill the target (e.g. Edict h3 overtime).
func apply_true_damage(amount: float, source: Node = null, tag: StringName = &"true_damage") -> float:
	if is_dead() or amount <= 0.0:
		return 0.0
	var dealt := minf(health, maxf(amount, 0.0))
	if dealt <= 0.0:
		return 0.0
	var ctx := {
		"source": source,
		"target": get_parent(),
		"health": self,
		"damage": dealt,
		"dealt": dealt,
		"absorbed": 0.0,
		"resolved_damage": dealt,
		"body_part": Hitbox.BodyPart.BODY,
		"cancelled": false,
		"killed": dealt >= health,
		"true_damage": true,
		"skip_damage_multiplier": true,
		"tag": tag,
		"proc_depth": 0,
	}
	_damage_resolution_depth += 1
	health = maxf(health - dealt, 0.0)
	last_damage_context = ctx
	damaged.emit(dealt, Hitbox.BodyPart.BODY, source)
	if is_dead():
		clear_hurt_grace()
		died.emit(source)
	after_damage.emit(ctx)
	_damage_resolution_depth -= 1
	if _damage_resolution_depth == 0:
		damage_resolved.emit()
	return dealt


## Deducts a fixed true-HP entry cost (e.g. Subconscious Rift), bypassing shields,
## absorbers, invulnerability, and damage-taken multipliers, while leaving at least
## `min_remaining` HP so entry can never kill the player.
func apply_rift_cost(amount: float, min_remaining: float = 1.0) -> float:
	if is_dead() or amount <= 0.0:
		return 0.0
	var floor_hp := clampf(min_remaining, 0.0, max_health)
	var target_hp := maxf(floor_hp, health - amount)
	var dealt := maxf(0.0, health - target_hp)
	if dealt <= 0.0:
		return 0.0
	var ctx := {
		"source": null,
		"target": get_parent(),
		"health": self,
		"damage": dealt,
		"dealt": dealt,
		"absorbed": 0.0,
		"resolved_damage": dealt,
		"body_part": Hitbox.BodyPart.BODY,
		"cancelled": false,
		"killed": false,
		"true_damage": true,
		"skip_damage_multiplier": true,
		"tag": &"rift_cost",
		"proc_depth": 0,
	}
	_damage_resolution_depth += 1
	health = target_hp
	last_damage_context = ctx
	damaged.emit(dealt, Hitbox.BodyPart.BODY, null)
	after_damage.emit(ctx)
	_damage_resolution_depth -= 1
	if _damage_resolution_depth == 0:
		damage_resolved.emit()
	return dealt


## Falling beyond an authored abyss is a lethal boundary, not an absorbable hit.
## It still supplies the same actual-HP/death events, once, for run settlement.
## Enemies always die outright; the player's lethal fall penalty may still be
## answered by a revival guard (Defiance, Stubborn Ember, Anchor Watch, Rift).
func _environmental_fatal(source: Node, context: Dictionary) -> float:
	return _environmental_hit(health, source, context)

## A fixed environmental HP cost bypasses combat shields and temporary immunity.
## Fatal boundaries still use all remaining HP; recoverable falls use a fixed cost.
func _environmental_hit(amount: float, source: Node, context: Dictionary) -> float:
	var dealt := minf(health, maxf(amount, 0.0))
	if dealt <= 0.0:
		return 0.0
	var ctx := context.duplicate()
	var env_tag: StringName = context.get("tag", &"abyss")
	ctx.merge({"source": source, "target": get_parent(), "health": self,
		"damage": dealt, "dealt": dealt, "absorbed": 0.0, "resolved_damage": dealt,
		"body_part": Hitbox.BodyPart.BODY, "cancelled": false, "killed": dealt >= health,
		"tag": env_tag, "proc_depth": 0}, true)
	var restored := 0.0
	if dealt >= health and team == 0 and not context.get("environmental_fatal", false) and lethal_guard.is_valid():
		restored = clampf(float(lethal_guard.call(ctx)), 0.0, max_health)
		if restored > 0.0:
			ctx.death_prevented = true
			ctx.restored_health = restored
	_damage_resolution_depth += 1
	health = maxf(health - dealt, 0.0)
	if restored > 0.0:
		health = restored
	last_damage_context = ctx
	damaged.emit(dealt, Hitbox.BodyPart.BODY, source)
	if is_dead():
		clear_hurt_grace()
		died.emit(source)
	if restored > 0.0:
		death_prevented.emit(restored, ctx)
	ctx.killed = is_dead()
	after_damage.emit(ctx)
	_damage_resolution_depth -= 1
	if _damage_resolution_depth == 0:
		damage_resolved.emit()
	return dealt


func grant_shield(amount: float) -> float:
	var before := shield_points
	shield_points = minf(shield_points + maxf(amount, 0.0), max_shield) if max_shield > 0.0 else shield_points + maxf(amount, 0.0)
	shield_changed.emit(shield_points)
	return shield_points - before

func break_shield() -> float:
	var removed := shield_points
	shield_points = 0.0
	_shield_recovery_left = shield_regeneration_delay
	shield_changed.emit(shield_points)
	return removed

func set_shield_regeneration_blocked(source: StringName, blocked_value: bool) -> void:
	if blocked_value:
		_shield_regen_blockers[source] = true
	else:
		_shield_regen_blockers.erase(source)

func regenerate_shield(amount: float) -> float:
	if shield_regeneration_blocked or is_dead() or max_shield <= 0.0:
		return 0.0
	return grant_shield(amount)

func grant_revival_invulnerability(duration: float) -> void:
	if duration <= 0.0:
		return
	_revival_invulnerable_left = maxf(_revival_invulnerable_left, duration)
	revival_invulnerable = _revival_invulnerable_left > 0.0


func revival_invulnerable_remaining() -> float:
	return _revival_invulnerable_left


func effective_hurt_grace_seconds() -> float:
	var base := hurt_grace_seconds if hurt_grace_seconds >= 0.0 else (DEFAULT_PLAYER_HURT_GRACE_SECONDS if team == 0 else 0.0)
	if base <= 0.0:
		return 0.0
	return minf(base, DEFAULT_UNBUFFERED_HURT_GRACE_SECONDS) if unbuffered else base


func grant_hurt_grace(duration: float) -> void:
	if duration <= 0.0:
		return
	_hurt_grace_left = maxf(_hurt_grace_left, duration)
	hurt_invulnerable = _hurt_grace_left > 0.0


func clear_hurt_grace() -> void:
	_hurt_grace_left = 0.0
	hurt_invulnerable = false


func hurt_grace_remaining() -> float:
	return _hurt_grace_left


func _physics_process(delta: float) -> void:
	if _revival_invulnerable_left > 0.0:
		if is_dead():
			_revival_invulnerable_left = 0.0
			revival_invulnerable = false
		else:
			_revival_invulnerable_left = maxf(0.0, _revival_invulnerable_left - delta)
			revival_invulnerable = _revival_invulnerable_left > 0.0
	if _hurt_grace_left > 0.0:
		if is_dead():
			_hurt_grace_left = 0.0
			hurt_invulnerable = false
		else:
			_hurt_grace_left = maxf(0.0, _hurt_grace_left - delta)
			hurt_invulnerable = _hurt_grace_left > 0.0
	if shield_regeneration_rate <= 0.0 or max_shield <= 0.0 or is_dead():
		return
	var regen_delta := delta
	if _shield_recovery_left > 0.0:
		var consumed := minf(_shield_recovery_left, regen_delta)
		_shield_recovery_left = maxf(0.0, _shield_recovery_left - consumed)
		regen_delta -= consumed
	if _shield_recovery_left <= 0.0 and regen_delta > 0.0:
		regenerate_shield(shield_regeneration_rate * regen_delta)
