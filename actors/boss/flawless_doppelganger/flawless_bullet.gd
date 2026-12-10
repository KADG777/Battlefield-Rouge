class_name FlawlessBullet
extends Projectile
const CRESCENT_SEGMENTS := 10
const CRESCENT_INNER := 0.34
const CRESCENT_OUTER := 0.56
var crescent := false
var is_verdict_bolt := false
var _prism_core: MeshInstance3D

func _ready() -> void:
	super._ready()
	_build_obsidian_gold_vfx()
	if crescent:
		_add_crescent()

func _build_obsidian_gold_vfx() -> void:
	var gold_core := Color(1.0, 0.86, 0.52) if is_verdict_bolt else Color(0.95, 0.82, 0.54)
	var plat_rim := Color(1.0, 0.98, 0.92)
	EnemyVfxStyle.strip_plastic_projectile_visuals(self, gold_core, 1.45 if is_verdict_bolt else 1.2, 2.8)
	var surge := EnemyVfxStyle.preset_surge()
	var t_scale := EnemyVfxStyle.trail_scale()

	_prism_core = MeshInstance3D.new()
	_prism_core.name = "ObsidianGoldLance"
	var rad := 0.105 if is_verdict_bolt else 0.085
	_prism_core.mesh = EnemyVfxStyle.crystal_bolt_mesh(rad * (1.0 + 0.18 * surge), 0.58, 0.52, 4)
	_prism_core.material_override = EnemyVfxStyle.make_projectile_material(
		3, gold_core, plat_rim, 0.27
	)
	_prism_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_prism_core.position.z = -0.24
	add_child(_prism_core)

	var trace := MeshInstance3D.new()
	trace.name = "VerdictTrace"
	trace.mesh = EnemyVfxStyle.crossed_trail_mesh((0.24 if is_verdict_bolt else 0.18) * (1.0 + 0.35 * surge), 1.35 * t_scale)
	trace.material_override = EnemyVfxStyle.make_trail_material(
		2, Color(0.92, 0.76, 0.42), Color(1.0, 0.98, 0.92), 0.61
	)
	trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trace.position.z = 0.06
	add_child(trace)

func reflect(new_source: CollisionObject3D, point: Vector3) -> void:
	super.reflect(new_source, point)
	boon_context["parried_pride_bolt"] = true
	boon_context["parried_verdict"] = is_verdict_bolt
	boon_context["tag"] = &"parried_projectile"

func _physics_process(delta: float) -> void:
	if is_instance_valid(source) and source.has_method("tempo_multiplier"):
		delta *= source.call("tempo_multiplier")
	if is_instance_valid(_prism_core):
		_prism_core.rotate_z(delta * 5.2 * boon_time_scale)
	super._physics_process(delta)

func _add_crescent() -> void:
	var surge := EnemyVfxStyle.preset_surge()
	var arc := MeshInstance3D.new()
	arc.name = "ObsidianGoldCrescent"
	arc.mesh = EnemyVfxStyle.crescent_blade_mesh(0.28, 0.72 if surge < 0.5 else 0.84, 1.02, 20)
	arc.material_override = EnemyVfxStyle.make_trail_material(
		3, Color(0.94, 0.78, 0.44), Color(1.0, 0.98, 0.92), 0.19
	)
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arc.position.z = -0.18
	add_child(arc)

	# Secondary dark obsidian spine bevel inside the crescent for luxury material contrast
	var spine := MeshInstance3D.new()
	spine.name = "CrescentObsidianSpine"
	spine.mesh = EnemyVfxStyle.crescent_blade_mesh(0.38, 0.56, 0.88, 16)
	spine.material_override = EnemyVfxStyle.make_projectile_material(
		3, Color(0.96, 0.82, 0.48), Color(1.0, 0.97, 0.90), 0.51
	)
	spine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spine.position.z = -0.15
	add_child(spine)
