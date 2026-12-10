class_name SorrowWaterShear
extends Projectile
## Anti-plastic crescent water-shear blade fired in a 3-way fan by Sorrow Mourner.
## Parryable by Mind Blade via standard Projectile PARRY sweep; lifts impact caustic
## ripple above Sorrow water surface via BoonVfxStyle.surface_y().

var effect_target: Player
var effect_key: StringName
var caster_ref: WeakRef
var _blade_mesh: MeshInstance3D
var _trail_mesh: MeshInstance3D


func _ready() -> void:
	tint = Projectile.realm_tint(&"sorrow")
	super._ready()
	_build_water_shear_vfx()
	impacted.connect(_on_hit)


func _build_water_shear_vfx() -> void:
	EnemyVfxStyle.strip_plastic_projectile_visuals(self, Color(0.14, 0.74, 1.0), 1.4, 2.8)
	var surge := EnemyVfxStyle.preset_surge()
	var t_scale := EnemyVfxStyle.trail_scale()

	_blade_mesh = MeshInstance3D.new()
	_blade_mesh.name = "WaterShearCrescent"
	_blade_mesh.mesh = EnemyVfxStyle.crescent_blade_mesh(0.24, 0.72, 1.05, 18)
	_blade_mesh.material_override = EnemyVfxStyle.make_projectile_material(
		0, Color(0.08, 0.62, 1.0), Color(0.75, 0.98, 1.0), 0.27
	)
	_blade_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_blade_mesh)

	_trail_mesh = MeshInstance3D.new()
	_trail_mesh.name = "WaterShearWake"
	_trail_mesh.mesh = EnemyVfxStyle.crossed_trail_mesh(0.26 * (1.0 + 0.3 * surge), 1.2 * t_scale)
	_trail_mesh.material_override = EnemyVfxStyle.make_trail_material(
		0, Color(0.08, 0.60, 1.0), Color(0.76, 0.98, 1.0), 0.14
	)
	_trail_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_mesh.position.z = 0.25
	add_child(_trail_mesh)


func _on_hit(hit: Node, point: Vector3) -> void:
	if get_parent() != null:
		var lifted := Vector3(point.x, BoonVfxStyle.surface_y(get_parent(), point, 0.04), point.z)
		EnemyVfxStyle.spawn_ground_ripple(
			get_parent(), lifted, 1.6, 4,
			Color(0.08, 0.62, 1.0), Color(0.78, 0.98, 1.0), Color(0.01, 0.03, 0.07), 0.56
		)
	if reflected or not is_instance_valid(effect_target) or caster_ref == null or not is_instance_valid(caster_ref.get_ref()):
		return
	if hit is Hitbox and (hit as Hitbox).health == effect_target.health and not effect_target.health.invulnerable and not effect_target.health.dash_invulnerable:
		effect_target.set_realm_effect(effect_key, {
			"owner": caster_ref.get_ref(),
			"duration": 1.6,
			"move_multiplier": 0.68,
		})
