class_name SlothGravityWell
extends Node3D
## Delayed gravitational anchor well spawned beneath a distant player.
## Pulls the player inward during telegraph, then collapses for area damage.
## Built strictly on PR #396 anti-plastic shader presets (EnemyVfxStyle + BoonVfxStyle).

const WELL_RADIUS := 4.6
const TELEGRAPH_TIME := 1.05
const FADE_TIME := 0.45
const PULL_SPEED := 3.6
const PULL_SLOW_MULTIPLIER := 0.72
const COLLAPSE_DAMAGE := 20.0
const COLLAPSE_MAX_HEIGHT := 2.1

var caster: SlothColossus
var victim: CharacterBody3D
var damage_scale := 1.0
var warnings_enabled := true
var elapsed := 0.0
var detonated := false
var hit_player := false

var _effect_source := StringName()
var _vortex_disc: MeshInstance3D
var _vortex_mat: ShaderMaterial
var _outer_halo: MeshInstance3D
var _halo_mat: ShaderMaterial
var _filament: MeshInstance3D
var _filament_mat: ShaderMaterial
var _light: OmniLight3D


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func telegraph_duration() -> float:
	var windup := caster.boon_windup_scale if is_instance_valid(caster) else 1.0
	return TELEGRAPH_TIME * windup


func _ready() -> void:
	_effect_source = StringName("sloth_gravity_well_%d" % get_instance_id())
	var parent := get_parent()
	if parent != null:
		var sy := BoonVfxStyle.surface_y(parent, global_position, 0.04)
		global_position.y = sy

	var surge := EnemyVfxStyle.preset_surge()

	_vortex_disc = MeshInstance3D.new()
	_vortex_disc.name = "GravityVortexDisc"
	_vortex_disc.mesh = BoonVfxStyle.ground_quad(WELL_RADIUS)
	_vortex_mat = EnemyVfxStyle.make_shockwave_material(
		2,
		Color(1.0, 0.62, 0.14),
		Color(1.0, 0.94, 0.58),
		Color(0.05, 0.03, 0.01),
		0.17
	)
	_vortex_mat.set_shader_parameter("progress", 0.35)
	_vortex_disc.material_override = _vortex_mat
	_vortex_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vortex_disc.position.y = 0.04
	add_child(_vortex_disc)

	_outer_halo = MeshInstance3D.new()
	_outer_halo.name = "GravityContractionHalo"
	_outer_halo.mesh = EnemyVfxStyle.carved_halo_mesh(WELL_RADIUS * 0.86, WELL_RADIUS, 0.09, 28)
	_halo_mat = EnemyVfxStyle.make_status_material(
		1,
		Color(1.0, 0.66, 0.16),
		Color(1.0, 0.94, 0.60),
		1.35 + 0.35 * surge
	)
	_outer_halo.material_override = _halo_mat
	_outer_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outer_halo.position.y = 0.14
	add_child(_outer_halo)

	_filament = MeshInstance3D.new()
	_filament.name = "GravityHelixFilament"
	_filament.mesh = BoonVfxStyle.helical_pillar_mesh(WELL_RADIUS * 0.42, 0.18, 3.2, 24)
	_filament_mat = EnemyVfxStyle.make_trail_material(
		1,
		Color(0.98, 0.56, 0.10),
		Color(1.0, 0.92, 0.58),
		0.29
	)
	_filament.material_override = _filament_mat
	_filament.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_filament.position.y = 0.05
	add_child(_filament)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.68, 0.22)
	_light.light_energy = 1.4
	_light.omni_range = WELL_RADIUS * 1.6
	_light.position = Vector3(0.0, 0.9, 0.0)
	add_child(_light)

	_sync_warning_visibility()


func _sync_warning_visibility() -> void:
	var show_tell := warnings_enabled and (not is_instance_valid(caster) or caster.warnings_enabled)
	if is_instance_valid(_vortex_disc):
		_vortex_disc.visible = show_tell or detonated
	if is_instance_valid(_outer_halo):
		_outer_halo.visible = show_tell and not detonated
	if is_instance_valid(_filament):
		_filament.visible = show_tell and not detonated


func _physics_process(delta: float) -> void:
	if is_instance_valid(caster):
		if caster.state == Enemy.State.DEAD:
			_clear_pull_effect()
			queue_free()
			return
		if caster.boon_time_scale <= 0.0 or caster.boon_stunned:
			return
		delta *= caster.boon_time_scale * caster.effective_attack_scale()

	elapsed += delta
	_sync_warning_visibility()

	var dur := maxf(0.15, telegraph_duration())
	if not detonated:
		var prog := clampf(elapsed / dur, 0.0, 1.0)
		if is_instance_valid(_vortex_disc):
			_vortex_disc.rotate_y(-delta * (1.2 + prog * 2.8))
			_vortex_mat.set_shader_parameter("progress", lerpf(0.28, 0.98, prog))
		if is_instance_valid(_outer_halo):
			var shrink := lerpf(1.0, 0.28, prog * prog)
			_outer_halo.scale = Vector3(shrink, 1.0, shrink)
			_outer_halo.rotate_y(delta * (1.8 + prog * 3.2))
			_halo_mat.set_shader_parameter("intensity", lerpf(1.2, 2.4, prog))
		if is_instance_valid(_filament):
			var pinch := lerpf(1.0, 0.35, prog)
			_filament.scale = Vector3(pinch, lerpf(0.7, 1.35, prog), pinch)
			_filament.rotate_y(delta * (2.2 + prog * 4.0))
		if is_instance_valid(_light):
			_light.light_energy = lerpf(1.1, 3.2, prog)
		_apply_pull(delta, prog)
		if elapsed >= dur:
			_detonate()
		return

	var after := elapsed - dur
	var fade := clampf(1.0 - after / FADE_TIME, 0.0, 1.0)
	if is_instance_valid(_vortex_disc):
		var expand := lerpf(0.85, 1.22, 1.0 - fade)
		_vortex_disc.scale = Vector3(expand, 1.0, expand)
		_vortex_mat.set_shader_parameter("progress", fade)
	if is_instance_valid(_light):
		_light.light_energy = 4.2 * fade * fade
	if after >= FADE_TIME:
		queue_free()


func _apply_pull(delta: float, progress: float) -> void:
	if not is_instance_valid(victim):
		return
	var hp := victim.get_node_or_null("Health") as Health
	if hp != null and hp.is_dead():
		_clear_pull_effect()
		return
	var offset := global_position - victim.global_position
	var flat := Vector3(offset.x, 0.0, offset.z)
	var dist := flat.length()
	if dist <= WELL_RADIUS and absf(victim.global_position.y - global_position.y) <= COLLAPSE_MAX_HEIGHT + 0.6:
		if victim.has_method("set_realm_effect"):
			victim.call("set_realm_effect", _effect_source, {
				"owner": self,
				"move_multiplier": PULL_SLOW_MULTIPLIER,
			})
		var is_dashing := false
		if victim is Player and (victim as Player).dash != null:
			is_dashing = (victim as Player).dash.is_dashing()
		if not is_dashing and dist > 0.35:
			var inward := flat / dist
			var strength := PULL_SPEED * lerpf(0.75, 1.35, progress)
			victim.move_and_collide(inward * strength * delta)
	else:
		_clear_pull_effect()


func _detonate() -> void:
	detonated = true
	_clear_pull_effect()
	if is_instance_valid(_outer_halo):
		_outer_halo.hide()
	if is_instance_valid(_filament):
		_filament.hide()

	var parent := get_parent()
	if parent != null:
		EnemyVfxStyle.spawn_ground_ripple(
			parent, global_position, WELL_RADIUS * 1.12, 4,
			Color(1.0, 0.64, 0.14), Color(1.0, 0.94, 0.62), Color(0.05, 0.025, 0.01), 0.55
		)
		BoonVfxStyle.spawn_volumetric_burst(
			parent, global_position + Vector3.UP * 0.35,
			Color(1.0, 0.72, 0.24), 1.45, 0.45
		)

	if not is_instance_valid(victim):
		return
	var hp := victim.get_node_or_null("Health") as Health
	if hp == null or hp.is_dead():
		return
	var offset := victim.global_position - global_position
	var flat_dist := Vector2(offset.x, offset.z).length()
	var height_diff := victim.global_position.y - global_position.y
	if flat_dist <= WELL_RADIUS and height_diff >= -0.8 and height_diff <= COLLAPSE_MAX_HEIGHT:
		var source_node: Node = caster if is_instance_valid(caster) else self
		var dealt := hp.apply_damage(
			COLLAPSE_DAMAGE * damage_scale,
			Hitbox.BodyPart.BODY,
			source_node,
			{"tag": &"sloth_gravity_well"}
		)
		if dealt > 0.0:
			hit_player = true
			if victim.has_method("apply_external_impulse"):
				var pull_dir := Vector3(-offset.x, 0.0, -offset.z)
				if pull_dir.length_squared() < 0.01:
					pull_dir = Vector3.BACK
				victim.call("apply_external_impulse", pull_dir.normalized(), 6.5, 0.22)


func _clear_pull_effect() -> void:
	if is_instance_valid(victim) and victim.has_method("clear_realm_effect") and _effect_source != StringName():
		victim.call("clear_realm_effect", _effect_source)


func _exit_tree() -> void:
	_clear_pull_effect()
