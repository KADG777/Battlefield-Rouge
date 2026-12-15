class_name SlothLethargyCollapse
extends Node3D
## Signature Sloth two-stage counterplay hazard:
## 1) Applies a heavy Lethargy slow (0.24x walk speed) to the player that is
##    exempt from blocking or shortening Shift dash and breaks immediately on dash.
## 2) Projects a fixed 3.8m danger seal + descending obsidian-amber monolith over
##    the player's position. Walking under heavy slow (~1.15m in 1.15s) cannot
##    clear the seal; a single Shift dash (5.0m in 0.18s) shatters Lethargy and
##    escapes cleanly.
## All geometry uses PR #396 anti-plastic ShaderMaterials (EnemyVfxStyle / BoonVfxStyle).

const COLLAPSE_RADIUS := 3.8
const COLLAPSE_MAX_HEIGHT := 2.6
const TELEGRAPH_TIME_PHASE1 := 1.15
const TELEGRAPH_TIME_PHASE2 := 1.05
const MAX_TELEGRAPH_TEMPO := 1.35
const LETHARGY_MOVE_MULTIPLIER := 0.24
const LETHARGY_DURATION_PAD := 0.35
const COLLAPSE_DAMAGE := 32.0
const FADE_TIME := 0.45
const WEIGHT_START_HEIGHT := 6.4
const WEIGHT_IMPACT_HEIGHT := 0.14

var caster: SlothColossus
var victim: CharacterBody3D
var damage_scale := 1.0
var warnings_enabled := true
var elapsed := 0.0
var detonated := false
var hit_player := false
var broken_by_dash := false

var _effect_source := StringName()
var _base_telegraph := TELEGRAPH_TIME_PHASE1
var _seal_disc: MeshInstance3D
var _seal_mat: ShaderMaterial
var _boundary_ring: MeshInstance3D
var _boundary_mat: ShaderMaterial
var _timing_halo: MeshInstance3D
var _timing_mat: ShaderMaterial
var _weight_spire: MeshInstance3D
var _weight_mat: ShaderMaterial
var _plumb_line: MeshInstance3D
var _plumb_mat: ShaderMaterial
var _foot_anchor: MeshInstance3D
var _foot_mat: ShaderMaterial
var _light: OmniLight3D
var _audio: AudioStreamPlayer3D


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func telegraph_duration() -> float:
	var windup := caster.boon_windup_scale if is_instance_valid(caster) else 1.0
	return _base_telegraph * windup


func effective_tempo() -> float:
	if not is_instance_valid(caster):
		return 1.0
	return minf(caster.effective_attack_scale(), MAX_TELEGRAPH_TEMPO)


func _ready() -> void:
	_effect_source = StringName("sloth_lethargy_%d" % get_instance_id())
	_base_telegraph = TELEGRAPH_TIME_PHASE2 if (is_instance_valid(caster) and caster.boss_phase >= 2) else TELEGRAPH_TIME_PHASE1
	var parent := get_parent()
	if parent != null:
		global_position.y = BoonVfxStyle.surface_y(parent, global_position, 0.04)

	_apply_lethargy_slow()
	_build_visuals()
	_sync_warning_visibility()


func _apply_lethargy_slow() -> void:
	if not is_instance_valid(victim):
		return
	var hp := victim.get_node_or_null("Health") as Health
	if hp != null and hp.is_dead():
		return
	var real_telegraph := telegraph_duration() / maxf(effective_tempo(), 0.25)
	if victim.has_method("set_realm_effect"):
		victim.call("set_realm_effect", _effect_source, {
			"owner": self,
			"duration": real_telegraph + LETHARGY_DURATION_PAD,
			"move_multiplier": LETHARGY_MOVE_MULTIPLIER,
			"lethargy": true,
			"break_on_dash": true,
		})
	if victim is Player and (victim as Player).realm_effects != null:
		var effects := (victim as Player).realm_effects
		if not effects.lethargy_broken.is_connected(_on_lethargy_broken):
			effects.lethargy_broken.connect(_on_lethargy_broken)


func _build_visuals() -> void:
	var surge := EnemyVfxStyle.preset_surge()

	_seal_disc = MeshInstance3D.new()
	_seal_disc.name = "LethargySealDisc"
	_seal_disc.mesh = BoonVfxStyle.ground_quad(COLLAPSE_RADIUS)
	_seal_mat = EnemyVfxStyle.make_shockwave_material(
		2,
		Color(0.95, 0.54, 0.12),
		Color(1.0, 0.90, 0.52),
		Color(0.04, 0.025, 0.01),
		0.23
	)
	_seal_mat.set_shader_parameter("progress", 0.22)
	_seal_disc.material_override = _seal_mat
	_seal_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_seal_disc.position.y = 0.04
	add_child(_seal_disc)

	_boundary_ring = MeshInstance3D.new()
	_boundary_ring.name = "LethargyBoundaryRing"
	_boundary_ring.mesh = EnemyVfxStyle.radial_wave_band_mesh(0.90, PI, 64, 4)
	_boundary_mat = EnemyVfxStyle.make_shockwave_material(
		0,
		Color(1.0, 0.60, 0.14),
		Color(1.0, 0.93, 0.58),
		Color(0.05, 0.03, 0.01),
		0.11
	)
	_boundary_mat.set_shader_parameter("wave_radius", 0.92)
	_boundary_ring.material_override = _boundary_mat
	_boundary_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boundary_ring.position.y = 0.06
	_boundary_ring.scale = Vector3(COLLAPSE_RADIUS, 1.0, COLLAPSE_RADIUS)
	add_child(_boundary_ring)

	_timing_halo = MeshInstance3D.new()
	_timing_halo.name = "LethargyTimingHalo"
	_timing_halo.mesh = EnemyVfxStyle.carved_halo_mesh(COLLAPSE_RADIUS * 0.88, COLLAPSE_RADIUS, 0.085, 32)
	_timing_mat = EnemyVfxStyle.make_status_material(
		1,
		Color(1.0, 0.64, 0.16),
		Color(1.0, 0.93, 0.58),
		1.30 + 0.30 * surge
	)
	_timing_halo.material_override = _timing_mat
	_timing_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_timing_halo.position.y = 0.14
	add_child(_timing_halo)

	_weight_spire = MeshInstance3D.new()
	_weight_spire.name = "LethargyWeightSpire"
	_weight_spire.mesh = EnemyVfxStyle.crystal_spire_mesh(0.62, 2.3, 6)
	_weight_mat = EnemyVfxStyle.make_shatter_material(
		0,
		Color(0.08, 0.065, 0.055),
		Color(0.96, 0.58, 0.14),
		Color(1.0, 0.90, 0.50),
		0.19
	)
	_weight_spire.material_override = _weight_mat
	_weight_spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_weight_spire.position.y = WEIGHT_START_HEIGHT
	_weight_spire.rotation.x = PI
	add_child(_weight_spire)

	_plumb_line = MeshInstance3D.new()
	_plumb_line.name = "LethargyPlumbLine"
	_plumb_line.mesh = BoonVfxStyle.helical_pillar_mesh(0.16, 0.06, WEIGHT_START_HEIGHT, 20)
	_plumb_mat = EnemyVfxStyle.make_trail_material(
		1,
		Color(0.98, 0.56, 0.12),
		Color(1.0, 0.92, 0.56),
		0.31
	)
	_plumb_line.material_override = _plumb_mat
	_plumb_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plumb_line.position.y = 0.05
	add_child(_plumb_line)

	_foot_anchor = MeshInstance3D.new()
	_foot_anchor.name = "LethargyFootAnchor"
	_foot_anchor.top_level = true
	_foot_anchor.mesh = EnemyVfxStyle.carved_halo_mesh(0.54, 0.72, 0.06, 20)
	_foot_mat = EnemyVfxStyle.make_status_material(
		1,
		Color(0.98, 0.58, 0.14),
		Color(1.0, 0.92, 0.56),
		1.45 + 0.25 * surge
	)
	_foot_anchor.material_override = _foot_mat
	_foot_anchor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_foot_anchor)
	_sync_foot_anchor(0.0)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.66, 0.20)
	_light.light_energy = 1.25
	_light.omni_range = COLLAPSE_RADIUS * 1.65
	_light.position = Vector3(0.0, 1.0, 0.0)
	add_child(_light)

	_audio = AudioStreamPlayer3D.new()
	_audio.stream = SlothAttack._tone(false)
	_audio.unit_size = 16.0
	_audio.volume_db = -7.0
	add_child(_audio)
	if warnings_enabled and (not is_instance_valid(caster) or caster.warnings_enabled):
		_audio.play()


func _sync_warning_visibility() -> void:
	var show_tell := warnings_enabled and (not is_instance_valid(caster) or caster.warnings_enabled)
	if is_instance_valid(_seal_disc):
		_seal_disc.visible = show_tell or detonated
	if is_instance_valid(_boundary_ring):
		_boundary_ring.visible = show_tell and not detonated
	if is_instance_valid(_timing_halo):
		_timing_halo.visible = show_tell and not detonated
	if is_instance_valid(_weight_spire):
		_weight_spire.visible = show_tell or detonated
	if is_instance_valid(_plumb_line):
		_plumb_line.visible = show_tell and not detonated
	var show_foot := show_tell and not detonated and not broken_by_dash and _has_active_lethargy()
	if is_instance_valid(_foot_anchor):
		_foot_anchor.visible = show_foot


func _has_active_lethargy() -> bool:
	if not is_instance_valid(victim):
		return false
	if victim is Player and (victim as Player).realm_effects != null:
		return (victim as Player).realm_effects.has_effect(_effect_source)
	return false


func _sync_foot_anchor(delta: float) -> void:
	if not is_instance_valid(_foot_anchor) or not is_instance_valid(victim):
		return
	_foot_anchor.global_position = Vector3(
		victim.global_position.x,
		victim.global_position.y + 0.09,
		victim.global_position.z
	)
	_foot_anchor.rotate_y(-delta * 1.6)


func _on_lethargy_broken(source: StringName) -> void:
	if source != _effect_source:
		return
	broken_by_dash = true
	if is_instance_valid(_foot_anchor):
		_foot_anchor.hide()
	var parent := get_parent()
	if parent != null and is_instance_valid(victim):
		BoonVfxStyle.spawn_volumetric_burst(
			parent,
			victim.global_position + Vector3.UP * 0.45,
			Color(1.0, 0.78, 0.30),
			0.70,
			0.26
		)


func _physics_process(delta: float) -> void:
	if is_instance_valid(caster):
		if caster.state == Enemy.State.DEAD:
			_clear_lethargy()
			queue_free()
			return
		if caster.boon_time_scale <= 0.0 or caster.boon_stunned:
			_sync_warning_visibility()
			return
		delta *= caster.boon_time_scale * effective_tempo()

	elapsed += delta
	_sync_warning_visibility()

	var dur := maxf(0.20, telegraph_duration())
	if not detonated:
		var prog := clampf(elapsed / dur, 0.0, 1.0)
		if is_instance_valid(_seal_disc):
			_seal_disc.rotate_y(-delta * (0.9 + prog * 2.2))
			_seal_mat.set_shader_parameter("progress", lerpf(0.22, 0.96, prog))
		if is_instance_valid(_boundary_ring):
			_boundary_ring.rotate_y(delta * 0.55)
		if is_instance_valid(_timing_halo):
			var shrink := lerpf(1.0, 0.16, prog * prog)
			_timing_halo.scale = Vector3(shrink, 1.0, shrink)
			_timing_halo.rotate_y(delta * (1.6 + prog * 3.0))
			_timing_mat.set_shader_parameter("intensity", lerpf(1.25, 2.35, prog))
		if is_instance_valid(_weight_spire):
			var drop := pow(prog, 2.2)
			_weight_spire.position.y = lerpf(WEIGHT_START_HEIGHT, WEIGHT_IMPACT_HEIGHT, drop)
			_weight_spire.rotate_y(delta * (0.8 + prog * 2.4))
		if is_instance_valid(_plumb_line):
			var pinch := lerpf(1.0, 0.25, prog)
			_plumb_line.scale = Vector3(pinch, lerpf(1.0, 0.12, prog * prog), pinch)
			_plumb_line.rotate_y(-delta * 2.6)
		if is_instance_valid(_light):
			_light.light_energy = lerpf(1.2, 3.0, prog)
		_sync_foot_anchor(delta)
		if elapsed >= dur:
			_detonate()
		return

	var after := elapsed - dur
	var fade := clampf(1.0 - after / FADE_TIME, 0.0, 1.0)
	if is_instance_valid(_seal_disc):
		var expand := lerpf(0.92, 1.18, 1.0 - fade)
		_seal_disc.scale = Vector3(expand, 1.0, expand)
		_seal_mat.set_shader_parameter("progress", fade)
	if is_instance_valid(_weight_spire):
		_weight_spire.position.y = WEIGHT_IMPACT_HEIGHT - (1.0 - fade) * 0.45
		var s := maxf(0.05, fade)
		_weight_spire.scale = Vector3(s, s, s)
	if is_instance_valid(_light):
		_light.light_energy = 3.6 * fade * fade
	if after >= FADE_TIME:
		queue_free()


func _detonate() -> void:
	detonated = true
	if is_instance_valid(_boundary_ring):
		_boundary_ring.hide()
	if is_instance_valid(_timing_halo):
		_timing_halo.hide()
	if is_instance_valid(_plumb_line):
		_plumb_line.hide()
	if is_instance_valid(_foot_anchor):
		_foot_anchor.hide()
	if is_instance_valid(_audio):
		_audio.stop()
		_audio.stream = SlothAttack._tone(true)
		_audio.volume_db = -5.0
		_audio.play()

	var parent := get_parent()
	if parent != null:
		EnemyVfxStyle.spawn_ground_ripple(
			parent, global_position, COLLAPSE_RADIUS * 1.10, 4,
			Color(1.0, 0.62, 0.14), Color(1.0, 0.94, 0.60), Color(0.05, 0.025, 0.01), 0.55
		)
		BoonVfxStyle.spawn_volumetric_burst(
			parent, global_position + Vector3.UP * 0.40,
			Color(1.0, 0.70, 0.22), 1.55, 0.42
		)

	if is_instance_valid(victim):
		var hp := victim.get_node_or_null("Health") as Health
		if hp != null and not hp.is_dead():
			var offset := victim.global_position - global_position
			var flat_dist := Vector2(offset.x, offset.z).length()
			var height_diff := victim.global_position.y - global_position.y
			if flat_dist <= COLLAPSE_RADIUS and height_diff >= -0.8 and height_diff <= COLLAPSE_MAX_HEIGHT:
				var source_node: Node = caster if is_instance_valid(caster) else self
				var dealt := hp.apply_damage(
					COLLAPSE_DAMAGE * damage_scale,
					Hitbox.BodyPart.BODY,
					source_node,
					{"tag": &"sloth_lethargy_collapse"}
				)
				if dealt > 0.0:
					hit_player = true
					if victim.has_method("apply_external_impulse"):
						var push := Vector3(offset.x, 0.0, offset.z)
						if push.length_squared() < 0.01:
							push = Vector3.BACK
						victim.call("apply_external_impulse", push.normalized(), 5.5, 0.20)
	_clear_lethargy()


func _clear_lethargy() -> void:
	if is_instance_valid(victim):
		if victim is Player and (victim as Player).realm_effects != null:
			var effects := (victim as Player).realm_effects
			if effects.lethargy_broken.is_connected(_on_lethargy_broken):
				effects.lethargy_broken.disconnect(_on_lethargy_broken)
		if victim.has_method("clear_realm_effect") and _effect_source != StringName():
			victim.call("clear_realm_effect", _effect_source)


func _exit_tree() -> void:
	_clear_lethargy()
	if is_instance_valid(_audio):
		_audio.stop()
		_audio.stream = null
