class_name CrystalSlumberStatus
extends Node3D
## Enemy-local crystallization and freeze status for Laser Aspect 3 ("残响·沉眠").
## Full-heat beam stacks crystallization to 100%, freezing the target for 1.5s
## and arming a +60% vulnerability multiplier on the next burst hit.

signal crystallized(target: Node3D, freeze_duration: float)
signal vulnerability_consumed(target: Node3D, bonus_damage: float)

const FREEZE_DURATION := 1.5
const NEXT_BURST_VULNERABILITY := 0.60
const PROGRESS_DECAY_DELAY := 1.2
const PROGRESS_DECAY_RATE := 0.18
const VULNERABILITY_GRACE_TIME := 0.08

const FREEZE_SOURCE := &"aspect_slumber_freeze"

var actor: Node3D
var health: Health
var progress := 0.0
var frozen_remaining := 0.0
var vulnerability_armed := false
var vulnerability_multiplier := 1.0 + NEXT_BURST_VULNERABILITY
var freeze_count := 0
var _since_stack := 0.0
var _previous_time_scale := 1.0
var _applied_stun := false
var _managed_boons: BoonManager
var _shell_visual: Node3D


func _ready() -> void:
	name = "CrystalSlumberStatus"
	if actor == null:
		actor = get_parent() as Node3D
	if health == null and actor != null:
		health = actor.get_node_or_null("Health") as Health
	if health != null:
		if not health.before_damage.is_connected(_on_before_damage):
			health.before_damage.connect(_on_before_damage)
		if not health.died.is_connected(_on_died):
			health.died.connect(_on_died)


func add_crystallization(amount: float, boons: BoonManager = null) -> bool:
	if health == null or health.is_dead() or amount <= 0.0:
		return false
	_since_stack = 0.0
	if frozen_remaining > 0.0:
		return false
	progress = minf(progress + amount, 1.0)
	if progress >= 1.0 - 0.0001:
		progress = 0.0
		_trigger_freeze(boons)
		return true
	return false


func is_frozen() -> bool:
	return frozen_remaining > 0.0


func has_vulnerability() -> bool:
	return vulnerability_armed


func _trigger_freeze(boons: BoonManager) -> void:
	freeze_count += 1
	var duration := FREEZE_DURATION
	if is_instance_valid(boons) and actor != null and "boon_time_scale" in actor:
		# Route through BoonManager.set_status so Boss Hard CC DR (1.0 -> 0.5 -> 0.25 -> immune) is enforced.
		_managed_boons = boons
		boons.set_status(actor, FREEZE_SOURCE, FREEZE_DURATION, 1.0, 0.0, true)
		duration = boons.status_remaining(actor, FREEZE_SOURCE)
		if duration > 0.0:
			frozen_remaining = duration
			_spawn_crystal_shell()
		else:
			_clear_freeze()
	else:
		_managed_boons = null
		if duration > 0.0:
			if not _applied_stun and actor != null and "boon_stunned" in actor and "boon_time_scale" in actor:
				_previous_time_scale = float(actor.boon_time_scale)
				actor.boon_stunned = true
				actor.boon_time_scale = 0.0
				_applied_stun = true
			frozen_remaining = maxf(frozen_remaining, duration)
			_spawn_crystal_shell()
	vulnerability_armed = true
	vulnerability_multiplier = 1.0 + NEXT_BURST_VULNERABILITY
	crystallized.emit(actor, duration)


func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	if health == null or health.is_dead() or not is_instance_valid(actor):
		_clear_freeze()
		queue_free()
		return
	if frozen_remaining > 0.0:
		if is_instance_valid(_managed_boons):
			frozen_remaining = _managed_boons.status_remaining(actor, FREEZE_SOURCE)
		else:
			frozen_remaining = maxf(frozen_remaining - delta, 0.0)
		if is_instance_valid(_shell_visual):
			_shell_visual.rotate_y(delta * 0.45)
		if frozen_remaining <= 0.0:
			_clear_freeze()
	elif progress > 0.0:
		_since_stack += delta
		if _since_stack >= PROGRESS_DECAY_DELAY:
			progress = maxf(progress - PROGRESS_DECAY_RATE * delta, 0.0)


func _on_before_damage(ctx: Dictionary) -> void:
	if not vulnerability_armed or ctx.get("cancelled", false):
		return
	# Continuous primary beam ticks never consume the +60% next-burst vulnerability;
	# only discrete bursts (melee, pulse, charged pulse cannon, non-beam shots, explosions) consume it.
	if bool(ctx.get("beam", false)) and not bool(ctx.get("pulse_burst", false)):
		return
	var base := maxf(float(ctx.get("damage", 0.0)), 0.0)
	if base <= 0.0:
		return
	var boosted := base * vulnerability_multiplier
	ctx["damage"] = boosted
	ctx["slumber_vulnerability_triggered"] = true
	vulnerability_armed = false
	vulnerability_consumed.emit(actor, boosted - base)


func _clear_freeze() -> void:
	frozen_remaining = 0.0
	if is_instance_valid(_managed_boons) and is_instance_valid(actor):
		_managed_boons.clear_status(actor, FREEZE_SOURCE)
	_managed_boons = null
	if _applied_stun and is_instance_valid(actor) and "boon_stunned" in actor and "boon_time_scale" in actor:
		actor.boon_stunned = false
		actor.boon_time_scale = maxf(_previous_time_scale, 0.01) if _previous_time_scale > 0.0 else 1.0
	_applied_stun = false
	if is_instance_valid(_shell_visual):
		_shell_visual.queue_free()
	_shell_visual = null


func _spawn_crystal_shell() -> void:
	if is_instance_valid(_shell_visual) or actor == null:
		return
	var surge := EnemyVfxStyle.preset_surge()
	var root := Node3D.new()
	root.name = "CrystalFreezeShell"
	root.position = Vector3(0.0, 0.02, 0.0)

	var mat := EnemyVfxStyle.make_status_material(
		1, Color(0.18, 0.72, 0.80), Color(0.84, 0.98, 1.0), 1.0
	)

	# Asymmetric refractive frost-obsidian crystal spires erupting tightly around the frozen host
	var count := 6 if surge < 0.5 else 9
	for i in count:
		var shard := MeshInstance3D.new()
		var h := (1.42 if i % 2 == 0 else 1.08) * (1.0 + 0.12 * surge)
		shard.mesh = EnemyVfxStyle.crystal_spire_mesh(0.18 if i % 2 == 0 else 0.14, h, 5)
		shard.material_override = mat
		var angle := float(i) * TAU / float(count) + 0.2
		var radial := 0.44 if i % 2 == 0 else 0.36
		shard.position = Vector3(cos(angle) * radial, 0.0, sin(angle) * radial)
		# Lean inward like locking crystal jaws encasing the enemy
		var lean := -0.18 if i % 2 == 0 else 0.14
		shard.rotation = Vector3(sin(angle) * lean, -angle, -cos(angle) * lean)
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(shard)

	# Frost-fractured stasis base glyph beneath the frozen enemy
	var frost_base := MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2(1.65, 1.65)
	frost_base.mesh = disc
	frost_base.material_override = EnemyVfxStyle.make_shockwave_material(
		3, Color(0.18, 0.74, 0.82), Color(0.84, 0.98, 1.0), Color(0.01, 0.03, 0.04), 0.71
	)
	frost_base.position.y = 0.03
	frost_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(frost_base)

	actor.add_child(root)
	_shell_visual = root


func _on_died(_source: Node) -> void:
	_clear_freeze()
	queue_free()


func _exit_tree() -> void:
	_clear_freeze()
