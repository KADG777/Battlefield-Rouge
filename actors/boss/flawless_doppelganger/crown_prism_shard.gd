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
var _core_mat: StandardMaterial3D
var _tether_mat: StandardMaterial3D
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

	var obsidian_mat := StandardMaterial3D.new()
	obsidian_mat.albedo_color = OBSIDIAN
	obsidian_mat.metallic = 0.28
	obsidian_mat.roughness = 0.64
	obsidian_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	obsidian_mat.rim_enabled = true
	obsidian_mat.rim = 0.55
	obsidian_mat.rim_tint = 0.7

	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = PLATINUM_GOLD
	_core_mat.metallic = 0.68
	_core_mat.roughness = 0.12
	_core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_core_mat.emission_enabled = true
	_core_mat.emission = PLATINUM_GOLD
	_core_mat.emission_energy_multiplier = 2.8

	_obsidian_mesh = MeshInstance3D.new()
	_obsidian_mesh.mesh = ExtremeCrownAura._bipyramid_mesh(0.30, 1.15)
	_obsidian_mesh.material_override = obsidian_mat
	_obsidian_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_obsidian_mesh)

	_core_mesh = MeshInstance3D.new()
	_core_mesh.mesh = ExtremeCrownAura._bipyramid_mesh(0.19, 1.38)
	_core_mesh.material_override = _core_mat
	_core_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core_mesh)

	_tether_mat = StandardMaterial3D.new()
	_tether_mat.albedo_color = Color(0.92, 0.87, 0.74, 0.42)
	_tether_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tether_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tether_mat.emission_enabled = true
	_tether_mat.emission = PLATINUM_GOLD
	_tether_mat.emission_energy_multiplier = 2.0

	_tether_cyl = CylinderMesh.new()
	_tether_cyl.top_radius = 0.022
	_tether_cyl.bottom_radius = 0.032
	_tether_cyl.radial_segments = 6
	_tether_cyl.height = 1.0

	_tether_mesh = MeshInstance3D.new()
	_tether_mesh.mesh = _tether_cyl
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
	var side := axis.cross(Vector3.FORWARD)
	if side.length_squared() < 0.001:
		side = axis.cross(Vector3.RIGHT)
	side = side.normalized()
	_tether_mesh.global_transform = Transform3D(Basis(side, axis, side.cross(axis).normalized()), (origin + anchor_world) * 0.5)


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
		_core_mat.emission_energy_multiplier = 6.5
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
	if _core_mat != null and is_instance_valid(health):
		var dmg_ratio := 1.0 - clampf(health.health / maxf(health.max_health, 1.0), 0.0, 1.0)
		_core_mat.emission_energy_multiplier = 2.2 + 0.55 * sin(_time * 4.0 + float(orbit_index)) + dmg_ratio * 2.2
