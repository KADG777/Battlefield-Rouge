class_name SlothShieldPylon
extends StaticBody3D
## Shootable crystal pylon summoned by SlothColossus at 70% and 35% HP.
## While alive, channels damage mitigation to the Colossus via a visible shader
## tether and periodically emits a jumpable outward amber shockwave pulse.
## Built strictly on PR #396 anti-plastic presets (EnemyVfxStyle + BoonVfxStyle).

signal destroyed(pylon: SlothShieldPylon)

const BASE_HEALTH := 240.0
const PULSE_INTERVAL := 4.2
const PULSE_SPEED := 12.5
const PULSE_MAX_RADIUS := 15.0
const PULSE_DAMAGE := 12.0

var owner_boss: SlothColossus
var target: CharacterBody3D
var damage_scale := 1.0
var hp_scale := 1.0
var tempo_scale := 1.0
var warnings_enabled := true
var pulse_timer := 2.4
var pulses_emitted := 0
var is_destroyed := false

var health: Health
var hitbox: Hitbox

var _spire: MeshInstance3D
var _core: MeshInstance3D
var _halo: MeshInstance3D
var _tether: MeshInstance3D
var _light: OmniLight3D
var _active_pulses: Array[Dictionary] = []
var _spin := 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# Use ENEMIES layer (not WORLD) so player melee/blast WORLD LOS rays never self-occlude on the pylon body.
	collision_layer = CollisionLayers.ENEMIES
	collision_mask = CollisionLayers.NONE


func _ready() -> void:
	var parent := get_parent()
	if parent != null:
		global_position.y = BoonVfxStyle.surface_y(parent, global_position, 0.0)

	# Solid low base collision so players don't walk through the monolith.
	var body_shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.62
	cyl.height = 2.6
	body_shape.shape = cyl
	body_shape.position = Vector3(0.0, 1.3, 0.0)
	add_child(body_shape)

	# Shootable enemy-team Health + Hitbox so all player weapons & blade work directly.
	health = Health.new()
	health.name = "Health"
	health.team = 1
	health.max_health = roundf(BASE_HEALTH * maxf(0.5, hp_scale))
	health.health = health.max_health
	health.headshot_multiplier = 1.0
	add_child(health)
	health.died.connect(_on_died)

	hitbox = Hitbox.new()
	hitbox.name = "Hitbox"
	hitbox.body_part = Hitbox.BodyPart.BODY
	hitbox.health_path = NodePath("../Health")
	var hit_shape := CollisionShape3D.new()
	var hit_cyl := CylinderShape3D.new()
	hit_cyl.radius = 0.92
	hit_cyl.height = 3.0
	hit_shape.shape = hit_cyl
	hit_shape.position = Vector3(0.0, 1.5, 0.0)
	hitbox.add_child(hit_shape)
	add_child(hitbox)

	_build_visuals()
	_update_tether()


func _build_visuals() -> void:
	var surge := EnemyVfxStyle.preset_surge()

	# Faceted dark obsidian-amber outer crystal spire (shader-driven shatter material).
	_spire = MeshInstance3D.new()
	_spire.name = "PylonCrystalSpire"
	_spire.mesh = EnemyVfxStyle.crystal_spire_mesh(0.54, 2.85, 6)
	_spire.material_override = EnemyVfxStyle.make_shatter_material(
		1,
		Color(0.11, 0.08, 0.05),
		Color(0.98, 0.64, 0.16),
		Color(1.0, 0.92, 0.56),
		0.17
	)
	_spire.position = Vector3(0.0, 0.02, 0.0)
	add_child(_spire)

	# Floating luminous amber prism hovering above the spire apex.
	_core = MeshInstance3D.new()
	_core.name = "PylonEnergyCore"
	_core.mesh = BoonVfxStyle.faceted_crystal_mesh(0.28, 1.15, 6, true, 0.38)
	_core.material_override = EnemyVfxStyle.make_projectile_material(
		1,
		Color(1.0, 0.68, 0.16),
		Color(1.0, 0.95, 0.64),
		0.41
	)
	_core.position = Vector3(0.0, 2.55, 0.0)
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core)

	# Orbiting carved brass/amber stator halo.
	_halo = MeshInstance3D.new()
	_halo.name = "PylonOrbitHalo"
	_halo.mesh = EnemyVfxStyle.carved_halo_mesh(0.72, 0.92, 0.085, 20)
	_halo.material_override = EnemyVfxStyle.make_status_material(
		1,
		Color(1.0, 0.66, 0.16),
		Color(1.0, 0.92, 0.56),
		1.3 + 0.3 * surge
	)
	_halo.position = Vector3(0.0, 1.85, 0.0)
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_halo)

	# Shader-driven braided obsidian-gold energy tether linking pylon apex to Colossus hub.
	_tether = MeshInstance3D.new()
	_tether.name = "BossShieldTether"
	_tether.mesh = EnemyVfxStyle.crossed_trail_mesh(0.38, 1.0)
	_tether.material_override = EnemyVfxStyle.make_trail_material(
		4,
		Color(1.0, 0.66, 0.16),
		Color(1.0, 0.96, 0.68),
		0.23
	)
	_tether.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tether.top_level = true
	add_child(_tether)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.68, 0.22)
	_light.light_energy = 1.8
	_light.omni_range = 7.5
	_light.position = Vector3(0.0, 2.4, 0.0)
	add_child(_light)


func _physics_process(delta: float) -> void:
	if is_destroyed:
		return
	if is_instance_valid(owner_boss):
		if owner_boss.state == Enemy.State.DEAD:
			destroy_quietly()
			return
		if owner_boss.boon_time_scale <= 0.0 or owner_boss.boon_stunned:
			return
		delta *= owner_boss.boon_time_scale * maxf(0.5, tempo_scale)

	_spin += delta
	if is_instance_valid(_core):
		_core.rotation.y = _spin * 1.9
		_core.position.y = 2.55 + sin(_spin * 3.1) * 0.12
	if is_instance_valid(_halo):
		_halo.rotation.y = -_spin * 1.4
		_halo.rotation.x = sin(_spin * 1.6) * 0.22
	_update_tether()

	pulse_timer -= delta
	if pulse_timer <= 0.0:
		pulse_timer = PULSE_INTERVAL
		_emit_pulse()
	_update_pulses(delta)


func _update_tether() -> void:
	if not is_instance_valid(_tether):
		return
	if not is_instance_valid(owner_boss) or owner_boss.state == Enemy.State.DEAD:
		_tether.visible = false
		return
	var start := global_position + Vector3(0.0, 2.55, 0.0)
	var finish := owner_boss.clock_ray_origin()
	var span := finish - start
	var dist := span.length()
	if dist < 0.25:
		_tether.visible = false
		return
	_tether.visible = true
	var dir := span / dist
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	# crossed_trail_mesh spans z = 0..+length; look_at(start - dir) aligns +Z from start to finish.
	_tether.global_position = start
	_tether.look_at(start - dir, up)
	_tether.scale = Vector3(1.0, 1.0, dist)


func _emit_pulse() -> void:
	pulses_emitted += 1
	var ring := MeshInstance3D.new()
	ring.name = "PylonPulseWave"
	ring.mesh = EnemyVfxStyle.radial_wave_band_mesh(0.76, PI, 48, 4)
	var mat := EnemyVfxStyle.make_shockwave_material(
		0,
		Color(1.0, 0.64, 0.14),
		Color(1.0, 0.94, 0.60),
		Color(0.06, 0.035, 0.012),
		0.11 * float(pulses_emitted)
	)
	mat.set_shader_parameter("wave_radius", 0.2)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var base_y := BoonVfxStyle.surface_y(self, global_position, 0.06) - global_position.y
	ring.position = Vector3(0.0, base_y, 0.0)
	ring.scale = Vector3(0.4, 1.0, 0.4)
	ring.visible = warnings_enabled and (not is_instance_valid(owner_boss) or owner_boss.warnings_enabled)
	add_child(ring)
	_active_pulses.append({
		"radius": 0.4,
		"hit": false,
		"ring": ring,
		"mat": mat,
	})


func _update_pulses(delta: float) -> void:
	var show_tell := warnings_enabled and (not is_instance_valid(owner_boss) or owner_boss.warnings_enabled)
	for i in range(_active_pulses.size() - 1, -1, -1):
		var pulse: Dictionary = _active_pulses[i]
		var prev_r := float(pulse["radius"])
		var next_r := prev_r + PULSE_SPEED * delta
		pulse["radius"] = next_r
		var ring := pulse["ring"] as MeshInstance3D
		var mat := pulse["mat"] as ShaderMaterial
		if is_instance_valid(ring):
			ring.visible = show_tell
			ring.scale = Vector3(next_r, 1.0, next_r)
		if is_instance_valid(mat):
			mat.set_shader_parameter("wave_radius", clampf(next_r / PULSE_MAX_RADIUS, 0.0, 1.0))
		_test_pulse_hit(pulse, prev_r, next_r)
		if next_r >= PULSE_MAX_RADIUS:
			if is_instance_valid(ring):
				ring.queue_free()
			_active_pulses.remove_at(i)


func _test_pulse_hit(pulse: Dictionary, prev_r: float, next_r: float) -> void:
	if bool(pulse["hit"]) or not is_instance_valid(target):
		return
	var hp := target.get_node_or_null("Health") as Health
	if hp == null or hp.is_dead():
		return
	var offset := target.global_position - global_position
	var dist := Vector2(offset.x, offset.z).length()
	if dist < prev_r - 0.55 or dist > next_r + 0.55 or dist > PULSE_MAX_RADIUS:
		return
	# Low-altitude ring: jumping cleanly clears it.
	if offset.y > 0.40 or offset.y < -0.6:
		return
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.6,
		target.global_position + Vector3.UP * 0.6,
		CollisionLayers.WORLD,
		[get_rid()]
	)
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return
	pulse["hit"] = true
	var src: Node = owner_boss if is_instance_valid(owner_boss) else self
	hp.apply_damage(PULSE_DAMAGE * damage_scale, Hitbox.BodyPart.BODY, src, {"tag": &"sloth_pylon_pulse"})


func _on_died(_source: Node) -> void:
	if is_destroyed:
		return
	is_destroyed = true
	_clear_pulses()
	var parent := get_parent()
	if parent != null:
		EnemyVfxStyle.spawn_ground_ripple(
			parent, global_position, 3.2, 4,
			Color(1.0, 0.66, 0.16), Color(1.0, 0.94, 0.64), Color(0.05, 0.03, 0.01), 0.45
		)
		BoonVfxStyle.spawn_volumetric_burst(
			parent, global_position + Vector3.UP * 1.6,
			Color(1.0, 0.72, 0.24), 1.35, 0.42
		)
	destroyed.emit(self)
	queue_free()


func destroy_quietly() -> void:
	if is_destroyed:
		return
	is_destroyed = true
	_clear_pulses()
	queue_free()


func _clear_pulses() -> void:
	for pulse in _active_pulses:
		var ring := pulse.get("ring") as MeshInstance3D
		if is_instance_valid(ring):
			ring.queue_free()
	_active_pulses.clear()


func _exit_tree() -> void:
	_clear_pulses()
