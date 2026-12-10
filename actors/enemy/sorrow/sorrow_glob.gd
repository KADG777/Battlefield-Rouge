class_name SorrowGlob
extends Projectile
var effect_target: Player
var effect_key: StringName
var caster_ref: WeakRef
var _drop_mesh: MeshInstance3D
var _core_mesh: MeshInstance3D
var _trail_mesh: MeshInstance3D

func _ready() -> void:
	tint = Projectile.realm_tint(&"sorrow")
	super._ready()
	_build_liquid_obsidian_vfx()
	impacted.connect(_on_hit)

func _build_liquid_obsidian_vfx() -> void:
	EnemyVfxStyle.strip_plastic_projectile_visuals(self, Color(0.16, 0.72, 1.0), 1.35, 2.6)
	var surge := EnemyVfxStyle.preset_surge()
	var t_scale := EnemyVfxStyle.trail_scale()

	_drop_mesh = MeshInstance3D.new()
	_drop_mesh.name = "ObsidianWaterDrop"
	_drop_mesh.mesh = EnemyVfxStyle.teardrop_mesh(0.165 if surge < 0.5 else 0.195, 0.56 if surge < 0.5 else 0.66)
	_drop_mesh.material_override = EnemyVfxStyle.make_projectile_material(
		0, Color(0.08, 0.54, 0.96), Color(0.62, 0.94, 1.0), 0.17
	)
	_drop_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drop_mesh.position.z = -0.18
	add_child(_drop_mesh)

	# Sharp inner refractive core so player reads the center threat trajectory in 0.1s
	_core_mesh = MeshInstance3D.new()
	_core_mesh.name = "AbyssalRefractCore"
	_core_mesh.mesh = EnemyVfxStyle.crystal_bolt_mesh(0.065, 0.24, 0.20, 6)
	_core_mesh.material_override = EnemyVfxStyle.make_status_material(
		0, Color(0.18, 0.76, 1.0), Color(0.84, 0.98, 1.0), 1.0
	)
	_core_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core_mesh.position.z = -0.22
	add_child(_core_mesh)

	_trail_mesh = MeshInstance3D.new()
	_trail_mesh.name = "WaterMistWake"
	_trail_mesh.mesh = EnemyVfxStyle.crossed_trail_mesh(0.28 * (1.0 + 0.35 * surge), 1.05 * t_scale)
	_trail_mesh.material_override = EnemyVfxStyle.make_trail_material(
		0, Color(0.08, 0.52, 0.92), Color(0.72, 0.96, 1.0), 0.21
	)
	_trail_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_mesh.position.z = 0.04
	add_child(_trail_mesh)

func _physics_process(delta: float) -> void:
	if is_instance_valid(_core_mesh):
		_core_mesh.rotate_z(delta * 4.5 * boon_time_scale)
	super._physics_process(delta)

func _on_hit(hit: Node, point: Vector3) -> void:
	# Pure visual caustic splash ring on impact (zero gameplay RNG or hitbox change)
	if get_parent() != null:
		EnemyVfxStyle.spawn_ground_ripple(
			get_parent(), point, 1.35, 4,
			Color(0.08, 0.56, 0.98), Color(0.72, 0.96, 1.0), Color(0.01, 0.03, 0.06), 0.52
		)
	if reflected or not is_instance_valid(effect_target) or caster_ref == null or not is_instance_valid(caster_ref.get_ref()):
		return
	if hit is Hitbox and (hit as Hitbox).health == effect_target.health and not effect_target.health.invulnerable and not effect_target.health.dash_invulnerable:
		effect_target.set_realm_effect(effect_key,{"owner":caster_ref.get_ref(),"duration":2.5,"move_multiplier":0.45})
