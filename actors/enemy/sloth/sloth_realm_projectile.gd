class_name SlothRealmProjectile
extends Projectile
## Delayed crystal: its warning remains fixed while hovering. Only Retreater shards home.
var delay := 0.8
var homing_target: Node3D
var homing_time := 1.1
var age := 0.0
var released := false
var warning_visible := true
var _orb: MeshInstance3D
var _orb_mat: ShaderMaterial
var _shot_group: Node3D

static func launch(parent: Node, origin: Vector3, direction: Vector3, shooter: Enemy,
		amount: float, waiting: float, homing: Node3D = null) -> SlothRealmProjectile:
	var p := SlothRealmProjectile.new()
	p.source = shooter
	p.exclude = shooter._hitbox_rids.duplicate()
	p.damage = amount
	p.speed = 18.0 if homing == null else 13.0
	p.tint = Projectile.realm_tint(&"sloth")
	p.delay = waiting
	p.homing_target = homing
	p.warning_visible = shooter.warnings_enabled if "warnings_enabled" in shooter else true
	parent.add_child(p)
	p.global_position = origin
	p.look_at(origin+direction, Vector3.UP if absf(direction.y)<0.99 else Vector3.RIGHT)
	Events.projectile_registered.emit(p)
	return p

func _ready() -> void:
	super._ready()
	EnemyVfxStyle.strip_plastic_projectile_visuals(self, Color(1.0, 0.68, 0.22), 1.25, 2.5)
	var surge := EnemyVfxStyle.preset_surge()
	var t_scale := EnemyVfxStyle.trail_scale()

	# Hovering viscous amber warning nucleus (bubbles + glowing resin meniscus)
	_orb = MeshInstance3D.new()
	_orb.name = "AmberResinNucleus"
	var gem := SphereMesh.new()
	gem.radius = 0.165 if surge < 0.5 else 0.19
	gem.height = 0.38 if surge < 0.5 else 0.44
	gem.radial_segments = 18
	gem.rings = 10
	_orb.mesh = gem
	_orb_mat = EnemyVfxStyle.make_projectile_material(
		1, Color(0.96, 0.58, 0.12), Color(1.0, 0.88, 0.48), 0.31
	)
	_orb_mat.set_shader_parameter("charge_phase", 0.35)
	_orb.material_override = _orb_mat
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_orb)

	# Released aerodynamic amber resin lance + golden silk wake
	_shot_group = Node3D.new()
	_shot_group.name = "AmberResinLance"
	var body := MeshInstance3D.new()
	body.mesh = EnemyVfxStyle.teardrop_mesh(0.15 if surge < 0.5 else 0.175, 0.60)
	body.material_override = EnemyVfxStyle.make_projectile_material(
		1, Color(1.0, 0.64, 0.14), Color(1.0, 0.90, 0.50), 0.57
	)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.position.z = -0.22
	_shot_group.add_child(body)

	var silk := MeshInstance3D.new()
	silk.mesh = EnemyVfxStyle.crossed_trail_mesh(0.26 * (1.0 + 0.35 * surge), 1.15 * t_scale)
	silk.material_override = EnemyVfxStyle.make_trail_material(
		1, Color(0.95, 0.56, 0.10), Color(1.0, 0.90, 0.52), 0.43
	)
	silk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	silk.position.z = 0.05
	_shot_group.add_child(silk)

	add_child(_shot_group)
	_shot_group.hide()

func _physics_process(delta: float) -> void:
	if boon_time_scale <= 0.0:
		return
	age += delta*boon_time_scale
	if age < delay and not reflected:
		var prog := clampf(age / maxf(delay, 0.01), 0.0, 1.0)
		_orb.visible = warning_visible
		_orb.rotation.y += delta * (1.1 + prog * 2.0)
		_orb.scale = Vector3.ONE * (0.68 + prog * 0.38)
		_orb_mat.set_shader_parameter("charge_phase", prog)
		return
	if not released:
		released = true
		_orb.hide()
		_shot_group.show()
	if not reflected and is_instance_valid(homing_target) and age-delay < homing_time:
		var desired := (homing_target.global_position+Vector3.UP*1.0-global_position).normalized()
		var current := -global_basis.z
		var heading := current.slerp(desired, minf(delta*1.4,1.0)).normalized()
		look_at(global_position+heading, Vector3.UP if absf(heading.y)<0.99 else Vector3.RIGHT)
	super._physics_process(delta)
