class_name CrownPrismShard
extends Node3D
## Breakable orbiting obsidian-platinum crystal prism for Pride Phase 3
## ("Shattered Crown"). Players can shoot it, slash it with Mind Blade, or
## parry Pride's Platinum Verdict Bolt to shatter it and strip Pride's aegis.

signal shattered(shard: CrownPrismShard, reason: StringName)

const SHARD_HEALTH := 140.0
const OBSIDIAN := Color(0.055, 0.062, 0.082, 1.0)
const PLATINUM_GOLD := Color(0.91, 0.86, 0.74, 1.0)

var health: Health
var hitbox: Hitbox
var orbit_index := 0
var broken := false

var _obsidian_mesh: MeshInstance3D
var _core_mesh: MeshInstance3D
var _tether_mesh: MeshInstance3D
var _tether_cyl: CylinderMesh
var _core_mat: ShaderMaterial
var _tether_mat: ShaderMaterial
var _halo_ring: MeshInstance3D
var _time := 0.0
var _dissolve_left := -1.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _ready() -> void:
	health = Health.new()
	health.name = "Health"
	health.team = 1
	health.max_health = SHARD_HEALTH
	health.health = SHARD_HEALTH
	add_child(health)
	health.before_damage.connect(_on_before_damage)
	health.died.connect(_on_health_died)

	hitbox = Hitbox.new()
	hitbox.name = "ShardHitbox"
	hitbox.health = health
	hitbox.body_part = Hitbox.BodyPart.BODY
	hitbox.collision_layer = CollisionLayers.HITBOXES
	hitbox.collision_mask = CollisionLayers.NONE
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.68, 1.25, 0.68)
	shape.shape = box
	hitbox.add_child(shape)
	add_child(hitbox)

	var surge := EnemyVfxStyle.preset_surge()
	var obsidian_mat := EnemyVfxStyle.make_projectile_material(
		3, Color(0.92, 0.78, 0.46), Color(1.0, 0.96, 0.88), float(orbit_index) * 0.7
	)

	_core_mat = EnemyVfxStyle.make_shatter_material(
		0, Color(0.06, 0.025, 0.004), Color(0.95, 0.62, 0.14), Color(1.0, 0.90, 0.56), float(orbit_index) * 0.5
	)
	_core_mat.set_shader_parameter("fracture_age", 0.22)
	_core_mat.set_shader_parameter("detail_scale", 0.35)

	_obsidian_mesh = MeshInstance3D.new()
	_obsidian_mesh.mesh = ExtremeCrownAura._bipyramid_mesh(0.32, 1.18)
	_obsidian_mesh.material_override = obsidian_mat
	_obsidian_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_obsidian_mesh)

	_core_mesh = MeshInstance3D.new()
	_core_mesh.mesh = ExtremeCrownAura._bipyramid_mesh(0.17, 1.44)
	_core_mesh.material_override = _core_mat
	_core_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core_mesh)

	_halo_ring = MeshInstance3D.new()
	_halo_ring.name = "ShardFiligreeRing"
	_halo_ring.mesh = EnemyVfxStyle.carved_halo_mesh(0.38, 0.48, 0.055, 12)
	_halo_ring.material_override = EnemyVfxStyle.make_status_material(
		2, Color(0.96, 0.82, 0.48), Color(1.0, 0.97, 0.90), 0.95
	)
	_halo_ring.rotation_degrees = Vector3(18.0, 0.0, 14.0)
	_halo_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo_ring)

	_tether_mat = EnemyVfxStyle.make_trail_material(
		4, Color(0.94, 0.78, 0.44), Color(1.0, 0.98, 0.92), float(orbit_index) * 0.4
	)

	_tether_cyl = CylinderMesh.new()
	_tether_cyl.top_radius = 0.042 if surge < 0.5 else 0.058
	_tether_cyl.bottom_radius = 0.052 if surge < 0.5 else 0.072
	_tether_cyl.radial_segments = 12
	_tether_cyl.height = 1.0

	_tether_mesh = MeshInstance3D.new()
	_tether_mesh.mesh = EnemyVfxStyle.crossed_trail_mesh(0.16 if surge < 0.5 else 0.24, 1.0)
	_tether_mesh.material_override = _tether_mat
	_tether_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tether_mesh.top_level = true
	add_child(_tether_mesh)


func update_tether(anchor_world: Vector3) -> void:
	if broken or not is_instance_valid(_tether_mesh):
		return
	var origin := global_position
	var delta_vec := anchor_world - origin
	var dist := delta_vec.length()
	if dist < 0.05:
		_tether_mesh.hide()
		return
	_tether_mesh.show()
	_tether_cyl.height = dist
	var axis := delta_vec / dist
	var up_ref := Vector3.UP if absf(axis.y) < 0.98 else Vector3.RIGHT
	var x_axis := up_ref.cross(axis).normalized()
	var y_axis := axis.cross(x_axis).normalized()
	# crossed_trail_mesh extends along +Z from 0 to 1.0
	_tether_mesh.global_transform = Transform3D(Basis(x_axis, y_axis, axis * dist), origin)


func shatter(reason: StringName = &"direct") -> void:
	if broken:
		return
	broken = true
	if is_instance_valid(hitbox):
		hitbox.collision_layer = CollisionLayers.NONE
	if is_instance_valid(health) and not health.is_dead():
		health.health = 0.0
	if is_instance_valid(_tether_mesh):
		_tether_mesh.hide()
	if _core_mat != null:
		_core_mat.set_shader_parameter("fracture_age", 0.0)
		_core_mat.set_shader_parameter("preset_surge", 1.0)
	if get_parent() != null:
		EnemyVfxStyle.spawn_ground_ripple(
			get_parent(), global_position, 1.5, 4,
			Color(0.95, 0.80, 0.45), Color(1.0, 0.98, 0.92), Color(0.02, 0.02, 0.03), 0.45
		)
	_dissolve_left = 0.24
	shattered.emit(self, reason)


func _on_before_damage(ctx: Dictionary) -> void:
	if broken:
		ctx.cancelled = true
		return
	if bool(ctx.get("parried_verdict", false)) or bool(ctx.get("parried_pride_bolt", false)):
		ctx.cancelled = true
		shatter(&"parry")


func _on_health_died(_source: Node) -> void:
	shatter(&"damage")


func _process(delta: float) -> void:
	_time += delta
	if _dissolve_left >= 0.0:
		_dissolve_left -= delta
		var ratio := clampf(_dissolve_left / 0.24, 0.0, 1.0)
		scale = Vector3.ONE * maxf(0.05, ratio * 1.35)
		if _dissolve_left <= 0.0:
			queue_free()
		return
	if is_instance_valid(_obsidian_mesh):
		_obsidian_mesh.rotation.y += delta * 1.4
	if is_instance_valid(_core_mesh):
		_core_mesh.rotation.y -= delta * 2.1
	if is_instance_valid(_halo_ring):
		_halo_ring.rotation.y += delta * 1.8
		_halo_ring.rotation.z = 0.24 * sin(_time * 2.2 + float(orbit_index))
	if _core_mat != null and is_instance_valid(health):
		var dmg_ratio := 1.0 - clampf(health.health / maxf(health.max_health, 1.0), 0.0, 1.0)
		_core_mat.set_shader_parameter("fracture_age", clampf(0.22 - dmg_ratio * 0.22, 0.0, 0.4))
