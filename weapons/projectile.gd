class_name Projectile
extends Node3D
## Glowing tracer for enemy fire. Moves in a straight line and sweeps a ray each
## physics frame from its last position, so it cannot tunnel through thin
## geometry even at 30 m/s.

const MASK := CollisionLayers.WORLD | CollisionLayers.HITBOXES | CollisionLayers.PARRY
## The tracer is this many seconds of travel long, so it reads at any speed.
## Visible tracer length is speed x this. 0.025 keeps the "faster rounds read
## longer" relationship above TRACER_MIN_LENGTH (a 30 m/s round is 0.75 m), while
## still being far shorter than the old 0.035 that reached back into the gun.
const TRACER_SECONDS := 0.025
const TRACER_MIN_LENGTH := 0.7
## 四个领域的弹体配色。所有弹类都从这里取色，避免有的地方写橙、有的写金。
const REALM_TINTS := {
	&"sloth": Color("ffbc4f"),            # 金
	&"fear": Color(0.66, 0.28, 0.96),     # 紫
	&"wrath": Color(0.95, 0.16, 0.10),    # 红
	&"sorrow": Color(0.10, 0.65, 0.88),   # 蓝
}

static func realm_tint(realm: StringName) -> Color:
	return REALM_TINTS.get(realm, Color(1.0, 0.55, 0.2))

var speed := 30.0
var damage := 10.0
var max_distance := 45.0
## The shooter, passed to Health as the damage source (for the team check).
var source: Node
var exclude: Array[RID] = []
var tint := Color(1.0, 0.55, 0.2)

signal impacted(target: Node, point: Vector3)
var boon_time_scale := 1.0
var allow_friendly_fire := false
var boon_context: Dictionary = {}
var boon_hook: Callable
var reflected := false

var _travelled := 0.0
var _tracer_length := TRACER_MIN_LENGTH


static func spawn(parent: Node, from: Vector3, direction: Vector3, p_source: Node, p_damage: float,
		p_speed: float, p_exclude: Array[RID], p_tint: Color = Color(1.0, 0.55, 0.2),
		p_context: Dictionary = {}) -> Projectile:
	var projectile := Projectile.new()
	projectile.source = p_source
	projectile.damage = p_damage
	var speed_mult := 1.0
	if p_source != null and p_source.has_method("effective_projectile_speed_scale") and not bool(p_context.get("skip_edict_speed_scale", false)):
		speed_mult = maxf(0.1, float(p_source.call("effective_projectile_speed_scale")))
	projectile.speed = p_speed * speed_mult
	projectile.set_meta("edict_speed_scaled", true)
	projectile.exclude = p_exclude
	projectile.tint = p_tint
	if not p_context.is_empty():
		projectile.boon_context = p_context.duplicate(true)
		if bool(p_context.get("elite_split_child", false)):
			projectile.set_meta("elite_split_child", true)
	parent.add_child(projectile)
	projectile.global_position = from
	projectile.look_at(from + direction, Vector3.UP if absf(direction.y) < 0.99 else Vector3.FORWARD)
	Events.projectile_registered.emit(projectile)
	return projectile


func _ready() -> void:
	_tracer_length = maxf(TRACER_MIN_LENGTH, speed * TRACER_SECONDS)
	var p := WeaponVFXStyle.params()
	var ramp := WeaponVFXStyle.thermal_ramp_from_tint(tint)
	var width_scale := float(p["tracer_width_scale"])

	# 1. Faceted physical obsidian-crystal warhead at the leading tip (replaces plastic capsule)
	var warhead := MeshInstance3D.new()
	warhead.name = "CrystalWarhead"
	warhead.mesh = WeaponVFXStyle.crystal_warhead_mesh()
	warhead.material_override = WeaponVFXStyle.make_crystal_shard_material(
		ramp["outer"], ramp["mid"], Color(0.032, 0.035, 0.052, 1.0), 1.35,
		"proj_head_" + tint.to_html(false)
	)
	var head_len := clampf(_tracer_length * 0.28, 0.20, 0.42)
	var head_rad := 0.078 * width_scale
	warhead.scale = Vector3(head_rad, head_rad, head_len)
	warhead.position.z = -_tracer_length + head_len * 0.35
	warhead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(warhead)

	# 2. Volumetric plasma/prism energy wake with noise-dissolving tail & electric arcs
	var wake := MeshInstance3D.new()
	wake.name = "EnergyWake"
	wake.mesh = WeaponVFXStyle.cross_streak_mesh()
	wake.material_override = WeaponVFXStyle.make_ballistic_material(
		tint, float(p["projectile_hdr"]), 0.0, 1.25, 0.78, "proj_wake"
	)
	var wake_w := 0.175 * width_scale
	wake.scale = Vector3(wake_w, wake_w, _tracer_length)
	wake.position.z = -_tracer_length * 0.5
	wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wake)

	# 3. Inner high-energy cylindrical plasma sheath hugging the front half of the round
	var sheath := MeshInstance3D.new()
	sheath.name = "CoreSheath"
	sheath.mesh = WeaponVFXStyle.beam_cylinder_mesh(12)
	sheath.material_override = WeaponVFXStyle.make_ballistic_material(
		tint, float(p["projectile_hdr"]) * 1.15, 1.0, 0.9, 0.85, "proj_sheath"
	)
	sheath.rotation.x = PI * 0.5
	var sheath_len := _tracer_length * 0.58
	sheath.scale = Vector3(0.046 * width_scale, sheath_len, 0.046 * width_scale)
	sheath.position.z = -_tracer_length + sheath_len * 0.52
	sheath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sheath)

	# 4. Crisp anisotropic HDR star-glint at tip (reads end-on without washing screen as a blurry blob)
	var glint := MeshInstance3D.new()
	glint.name = "TipStarGlint"
	glint.mesh = WeaponVFXStyle.unit_quad_mesh()
	var glint_mat := WeaponVFXStyle.make_impact_burst_material(
		ramp["outer"], ramp["mid"], ramp["core"], 0.0,
		float(p["projectile_hdr"]) * 0.95, true, fmod(tint.h * 47.0, 32.0)
	)
	glint_mat.set_shader_parameter("progress", 0.14)
	glint_mat.set_shader_parameter("soft_distance", 0.16)
	glint.material_override = glint_mat
	var glint_s := 0.34 * width_scale
	glint.scale = Vector3.ONE * glint_s
	glint.position.z = -_tracer_length
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glint)

	var light := OmniLight3D.new()
	light.light_color = ramp["mid"]
	light.light_energy = 1.35 * float(p["hdr_scale"])
	light.omni_range = 1.9
	light.position.z = -_tracer_length
	add_child(light)


## Length of the visible tracer in metres. For tests.
func tracer_length() -> float:
	return _tracer_length


func _physics_process(delta: float) -> void:
	delta *= boon_time_scale
	if delta <= 0.0:
		return
	var from := global_position
	var to := _next_position(delta)
	var query := PhysicsRayQueryParameters3D.create(from, to, _collision_mask(), exclude)
	query.collide_with_areas = true
	query.hit_from_inside = true
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	# Skip inactive parry blades and allied hitboxes (unless friendly fire is enabled)
	# so enemy teammates standing in front never absorb shots meant for the player.
	while not hit.is_empty():
		if hit.collider is Area3D:
			var area := hit.collider as Area3D
			if area.has_method("try_parry") and area.try_parry(self, hit.position):
				return
		elif hit.collider is Hitbox and not allow_friendly_fire and _is_same_team_hitbox(hit.collider as Hitbox):
			pass
		else:
			break
		var skipped := query.exclude
		skipped.append((hit.collider as CollisionObject3D).get_rid())
		query.exclude = skipped
		hit = space.intersect_ray(query)
	if not hit.is_empty():
		# Sparks on walls only: a puff on the player's own hitbox would sit
		# right in front of the camera. The HUD damage flash covers that case.
		if not hit.collider is Hitbox:
			_hit_world(hit.position, hit.normal)
		else:
			var ctx := boon_context.duplicate()
			var box := hit.collider as Hitbox
			ctx.merge({"kind": &"proc", "tag": &"projectile", "proc_depth": 1,
				"source": source, "target": box.health.get_parent(), "health": box.health, "hitbox": box,
				"position": hit.position, "direction": -global_basis.z, "damage": damage,
				"base_damage": damage, "body_part": box.body_part, "critical": false,
				"critical_multiplier": 1.0, "cancelled": false}, false)
			ctx.allow_friendly_fire = allow_friendly_fire
			if boon_hook.is_valid():
				boon_hook.call(&"hit_before", ctx)
			var hp_before := box.health.health
			ctx.dealt = 0.0 if ctx.cancelled else box.apply_hit_at(maxf(ctx.damage, 0.0), source, hit.position, -global_basis.z, true, ctx)
			ctx.dealt = minf(ctx.dealt, hp_before)
			ctx.killed = box.health.is_dead()
			if boon_hook.is_valid():
				boon_hook.call(&"hit_after", ctx)
		impacted.emit(hit.collider as Node, hit.position)
		queue_free()
		return
	global_position = to
	_travelled += speed * delta
	if _travelled >= max_distance:
		queue_free()


func _next_position(delta: float) -> Vector3:
	return global_position - global_basis.z * speed * delta


func _collision_mask() -> int:
	if reflected or (is_instance_valid(source) and "team" in source and int(source.team) == 0):
		return MASK
	return MASK | CollisionLayers.DECOY_HITBOXES


func _is_same_team_hitbox(box: Hitbox) -> bool:
	return box.health != null and is_instance_valid(source) and "team" in source \
		and int(source.team) == box.health.team


func _hit_world(point: Vector3, normal: Vector3) -> void:
	Impact.spawn(get_parent(), point, normal, false)


## Transfer ownership atomically: the old shooter's exclusions must disappear,
## and the player's bodies must be excluded before the next swept step.
func reflect(new_source: CollisionObject3D, point: Vector3) -> void:
	var direction := global_basis.z.normalized()
	source = new_source
	reflected = true
	exclude = []
	_collect_exclusions(new_source)
	speed = maxf(60.0, speed * 1.8)
	damage = maxf(damage * 2.0, 55.0)
	_travelled = 0.0
	global_position = point
	look_at(point + direction, Vector3.UP if absf(direction.y) < 0.99 else Vector3.FORWARD)
	for child in get_children():
		if child is OmniLight3D:
			child.light_color = Color(1.0, 0.85, 0.4)


func _collect_exclusions(node: Node) -> void:
	if node is CollisionObject3D:
		exclude.append((node as CollisionObject3D).get_rid())
	for child in node.get_children():
		_collect_exclusions(child)
