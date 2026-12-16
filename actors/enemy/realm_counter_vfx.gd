class_name RealmCounterVfx
extends RefCounted
## Anti-plastic shader VFX helpers for four-realm counter feedback, Sorrow tidal
## telegraphs/eruptions, Sloth gravity pulses, and Anchor bastion halos.
## Uses EnemyVfxStyle + BoonVfxStyle shaders exclusively (zero raw UNSHADED
## primitives, zero global randf(), zero wall-clock reads).

const LABEL_DURATION := 1.05
const BURST_DURATION := 0.72


static func spawn_counter_burst(parent: Node, world_pos: Vector3, counter_id: StringName,
		label_text: String = "") -> Node3D:
	if not is_instance_valid(parent):
		return null
	var fx := CounterBurstFx.new()
	fx.counter_id = counter_id
	fx.label_text = label_text
	fx.spawn_origin = world_pos
	parent.add_child(fx)
	fx.global_position = world_pos
	return fx


static func spawn_tidal_telegraph(parent: Node, origin: Vector3, radius: float,
		duration: float) -> Node3D:
	if not is_instance_valid(parent):
		return null
	var fx := TidalTelegraphFx.new()
	fx.radius = maxf(radius, 0.6)
	fx.duration = maxf(duration, 0.1)
	parent.add_child(fx)
	var y := BoonVfxStyle.surface_y(parent, origin, 0.04)
	fx.global_position = Vector3(origin.x, y, origin.z)
	return fx


static func spawn_tidal_eruption(parent: Node, origin: Vector3, radius: float) -> Node3D:
	if not is_instance_valid(parent):
		return null
	var fx := TidalEruptionFx.new()
	fx.radius = maxf(radius, 0.8)
	parent.add_child(fx)
	var y := BoonVfxStyle.surface_y(parent, origin, 0.04)
	fx.global_position = Vector3(origin.x, y, origin.z)
	return fx


static func spawn_gravity_pulse(parent: Node, origin: Vector3, radius: float) -> Node3D:
	if not is_instance_valid(parent):
		return null
	var fx := GravityPulseFx.new()
	fx.radius = maxf(radius, 0.8)
	parent.add_child(fx)
	fx.global_position = Vector3(origin.x, origin.y + 0.06, origin.z)
	return fx


static func build_bastion_halo() -> MeshInstance3D:
	var halo := MeshInstance3D.new()
	halo.name = "BastionHalo"
	halo.mesh = EnemyVfxStyle.carved_halo_mesh(0.42, 0.62, 0.11, 16)
	halo.material_override = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SHIELD_CRYSTAL, {
		"active_amount": 0.92,
		"charged_amount": 0.72,
		"raised_amount": 0.85,
		"impact_amount": 0.0,
		"age": 0.0,
		"accent_color": Color(0.95, 0.72, 0.22, 1.0),
		"rim_highlight": Color(1.0, 0.94, 0.68, 1.0),
	})
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position = Vector3(0.0, 1.05, 0.0)
	return halo


static func build_bastion_tether() -> BastionTetherFx:
	return BastionTetherFx.new()


static func build_anchor_bell_prism() -> MeshInstance3D:
	var prism := MeshInstance3D.new()
	prism.name = "AnchorBellPrism"
	var mesh := SphereMesh.new()
	mesh.radius = 0.22
	mesh.height = 0.64
	mesh.radial_segments = 6
	mesh.rings = 2
	prism.mesh = mesh
	prism.material_override = EnemyVfxStyle.make_status_material(
		2, Color(0.96, 0.48, 0.04), Color(1.0, 0.80, 0.20), 1.18)
	prism.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return prism


class CounterBurstFx extends Node3D:
	var counter_id: StringName = &"sloth_vs_wrath"
	var label_text := ""
	var spawn_origin := Vector3.ZERO
	var _elapsed := 0.0
	var _ring_mat: ShaderMaterial
	var _crest_mat: ShaderMaterial
	var _crest_node: MeshInstance3D
	var _shards: Array[Dictionary] = []
	var _label: Label3D
	var _light: OmniLight3D

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE

	func _ready() -> void:
		var y_surface := BoonVfxStyle.surface_y(get_parent(), spawn_origin, 0.05)
		var ring_y_offset := y_surface - spawn_origin.y
		var label_color := Color(0.98, 0.92, 0.68)
		var outline_color := Color(0.08, 0.05, 0.04)
		var light_color := Color(0.95, 0.78, 0.35)

		match counter_id:
			&"sloth_vs_wrath":
				label_color = Color(0.98, 0.86, 0.42)
				outline_color = Color(0.14, 0.08, 0.02)
				light_color = Color(0.96, 0.74, 0.24)
				_build_stasis_ring(2.3, ring_y_offset)
				_build_spires(6, 0.95, 1.35, EnemyVfxStyle.make_status_material(
					2, Color(0.86, 0.64, 0.22), Color(1.0, 0.94, 0.72), 1.35))
			&"wrath_vs_sloth":
				label_color = Color(1.0, 0.54, 0.22)
				outline_color = Color(0.18, 0.03, 0.01)
				light_color = Color(1.0, 0.38, 0.12)
				_build_shockwave_ring(2.6, ring_y_offset, 0,
					Color(1.0, 0.36, 0.06), Color(1.0, 0.86, 0.42), Color(0.08, 0.02, 0.01))
				_build_shatter_shards(8, EnemyVfxStyle.make_shatter_material(
					0, Color(0.10, 0.06, 0.05), Color(1.0, 0.48, 0.12), Color(1.0, 0.84, 0.35)))
			&"fear_vs_sorrow":
				label_color = Color(0.86, 0.58, 1.0)
				outline_color = Color(0.08, 0.02, 0.16)
				light_color = Color(0.76, 0.36, 1.0)
				_build_shockwave_ring(2.4, ring_y_offset, 2,
					Color(0.64, 0.22, 0.96), Color(0.95, 0.82, 1.0), Color(0.04, 0.01, 0.09))
				_build_spires(6, 0.75, 1.55, EnemyVfxStyle.make_projectile_material(
					2, Color(0.72, 0.32, 1.0), Color(0.95, 0.86, 1.0)))
			&"sorrow_vs_fear":
				label_color = Color(0.56, 0.92, 1.0)
				outline_color = Color(0.01, 0.08, 0.16)
				light_color = Color(0.18, 0.76, 1.0)
				_build_sorrow_ripple(2.7, ring_y_offset)
				_build_sorrow_crest(1.35, 0.95, ring_y_offset)
			_:
				_build_shockwave_ring(2.0, ring_y_offset, 0,
					Color(0.95, 0.8, 0.35), Color(1.0, 0.96, 0.85), Color(0.05, 0.04, 0.03))

		_light = OmniLight3D.new()
		_light.light_color = light_color
		_light.light_energy = 2.4
		_light.omni_range = 4.6
		_light.position = Vector3(0.0, 1.2, 0.0)
		add_child(_light)

		if not label_text.is_empty():
			_label = Label3D.new()
			_label.text = label_text
			_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_label.no_depth_test = true
			_label.font_size = 44
			_label.outline_size = 11
			_label.pixel_size = 0.0055
			_label.modulate = label_color
			_label.outline_modulate = outline_color
			_label.position = Vector3(0.0, 2.05, 0.0)
			add_child(_label)

	func _build_stasis_ring(radius: float, y_offset: float) -> void:
		var ring := MeshInstance3D.new()
		ring.mesh = BoonVfxStyle.ground_quad(radius)
		_ring_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SLOTH_STASIS, {
			"progress": 0.0,
			"fade": 1.0,
			"mode_dome": 0.0,
			"amber_deep": Color(0.18, 0.12, 0.04, 1.0),
			"amber_gold": Color(0.96, 0.76, 0.24, 1.0),
			"glint_color": Color(1.0, 0.94, 0.72, 1.0),
			"intensity": 1.45,
		})
		ring.material_override = _ring_mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = Vector3(0.0, y_offset + 0.04, 0.0)
		add_child(ring)

	func _build_shockwave_ring(radius: float, y_offset: float, wave_mode: int,
			primary: Color, core: Color, dark: Color) -> void:
		var ring := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(radius * 2.0, radius * 2.0)
		ring.mesh = plane
		_ring_mat = EnemyVfxStyle.make_shockwave_material(wave_mode, primary, core, dark, 0.15)
		_ring_mat.set_shader_parameter("progress", 0.0)
		_ring_mat.set_shader_parameter("wave_radius", radius)
		ring.material_override = _ring_mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = Vector3(0.0, y_offset + 0.04, 0.0)
		add_child(ring)

	func _build_sorrow_ripple(radius: float, y_offset: float) -> void:
		var ring := MeshInstance3D.new()
		ring.mesh = BoonVfxStyle.ground_quad(radius)
		_ring_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
			"progress": 0.0,
			"deep_color": Color(0.01, 0.12, 0.28, 1.0),
			"crest_color": Color(0.16, 0.78, 1.0, 1.0),
			"foam_color": Color(0.84, 0.97, 1.0, 1.0),
			"intensity": 1.55,
		})
		ring.material_override = _ring_mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = Vector3(0.0, y_offset + 0.03, 0.0)
		add_child(ring)

	func _build_sorrow_crest(radius: float, height: float, y_offset: float) -> void:
		_crest_node = MeshInstance3D.new()
		_crest_node.mesh = BoonVfxStyle.breaking_crest_ring_mesh(radius, height, 32)
		_crest_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_CREST, {
			"progress": 0.0,
			"deep_color": Color(0.01, 0.10, 0.25, 1.0),
			"mid_color": Color(0.12, 0.66, 0.98, 1.0),
			"crest_silver": Color(0.86, 0.98, 1.0, 1.0),
			"intensity": 1.4,
		})
		_crest_node.material_override = _crest_mat
		_crest_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_crest_node.position = Vector3(0.0, y_offset, 0.0)
		add_child(_crest_node)

	func _build_spires(count: int, ring_r: float, height: float, mat: ShaderMaterial) -> void:
		var spire_mesh := EnemyVfxStyle.crystal_spire_mesh(0.14, height, 5)
		for i in count:
			var angle := float(i) / float(count) * TAU
			var dir := Vector3(cos(angle), 0.0, sin(angle))
			var spire := MeshInstance3D.new()
			spire.mesh = spire_mesh
			spire.material_override = mat
			spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spire.position = dir * ring_r
			spire.rotation = Vector3(sin(angle) * 0.24, -angle, -cos(angle) * 0.24)
			spire.scale = Vector3(0.85, 0.12, 0.85)
			add_child(spire)
			_shards.append({
				"node": spire,
				"mode": &"spire",
				"dir": dir,
				"base_scale": Vector3(0.85, 0.95 + 0.15 * float(i % 2), 0.85),
			})

	func _build_shatter_shards(count: int, mat: ShaderMaterial) -> void:
		var bolt_mesh := EnemyVfxStyle.crystal_bolt_mesh(0.11, 0.36, 0.22)
		for i in count:
			var angle := float(i) / float(count) * TAU + 0.2
			var dir := Vector3(cos(angle), 0.42 + 0.16 * float(i % 3), sin(angle)).normalized()
			var shard := MeshInstance3D.new()
			shard.mesh = bolt_mesh
			shard.material_override = mat
			shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shard.position = Vector3(0.0, 0.95, 0.0) + dir * 0.28
			shard.look_at_from_position(shard.position, shard.position + dir, Vector3.UP)
			add_child(shard)
			_shards.append({
				"node": shard,
				"mode": &"shard",
				"vel": dir * (4.2 + 0.8 * float(i % 2)),
				"mat": mat,
			})

	func _physics_process(delta: float) -> void:
		_elapsed += delta
		var burst_p := clampf(_elapsed / BURST_DURATION, 0.0, 1.0)
		var total_dur := LABEL_DURATION if _label != null else BURST_DURATION

		if _ring_mat != null:
			_ring_mat.set_shader_parameter("progress", burst_p)
			if counter_id == &"sloth_vs_wrath":
				_ring_mat.set_shader_parameter("fade", 1.0 - burst_p)
		if _crest_mat != null and is_instance_valid(_crest_node):
			_crest_mat.set_shader_parameter("progress", burst_p)
			var s := 0.55 + burst_p * 1.15
			_crest_node.scale = Vector3(s, maxf(0.15, 1.0 - burst_p * 0.55), s)
		if is_instance_valid(_light):
			_light.light_energy = maxf(0.0, 2.4 * (1.0 - burst_p))

		for entry in _shards:
			var node: MeshInstance3D = entry["node"]
			if not is_instance_valid(node):
				continue
			if entry["mode"] == &"spire":
				var rise := sin(minf(burst_p * 1.35, 1.0) * PI * 0.5)
				var fade := 1.0 - maxf(0.0, (burst_p - 0.55) / 0.45)
				var bs: Vector3 = entry["base_scale"]
				node.scale = Vector3(bs.x * fade, maxf(0.04, bs.y * rise * fade), bs.z * fade)
				node.visible = fade > 0.02
			else:
				var vel: Vector3 = entry["vel"]
				node.position += vel * delta
				vel.y -= 9.5 * delta
				entry["vel"] = vel
				node.rotate_x(delta * 4.5)
				node.rotate_y(delta * 3.2)
				var sc := maxf(0.01, 1.0 - burst_p)
				node.scale = Vector3.ONE * sc
				node.visible = burst_p < 0.98
				var smat: ShaderMaterial = entry["mat"]
				if smat != null:
					smat.set_shader_parameter("fracture_age", burst_p)

		if is_instance_valid(_label):
			var lp := clampf(_elapsed / LABEL_DURATION, 0.0, 1.0)
			_label.position.y = 2.05 + lp * 1.15
			var alpha := 1.0 if lp < 0.55 else clampf(1.0 - (lp - 0.55) / 0.45, 0.0, 1.0)
			var c := _label.modulate
			c.a = alpha
			_label.modulate = c
			var oc := _label.outline_modulate
			oc.a = alpha
			_label.outline_modulate = oc

		if _elapsed >= total_dur:
			queue_free()


class TidalTelegraphFx extends Node3D:
	var radius := 5.0
	var duration := 1.1
	var _elapsed := 0.0
	var _manual := false
	var _cancelled := false
	var _surface_mat: ShaderMaterial
	var _band_node: MeshInstance3D
	var _band_mat: ShaderMaterial

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE

	func _ready() -> void:
		var floor_disk := MeshInstance3D.new()
		floor_disk.mesh = BoonVfxStyle.ground_quad(radius)
		_surface_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
			"progress": 0.15,
			"deep_color": Color(0.01, 0.10, 0.26, 1.0),
			"crest_color": Color(0.14, 0.72, 1.0, 1.0),
			"foam_color": Color(0.84, 0.98, 1.0, 1.0),
			"intensity": 1.35,
		})
		floor_disk.material_override = _surface_mat
		floor_disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(floor_disk)

		_band_node = MeshInstance3D.new()
		_band_node.mesh = EnemyVfxStyle.radial_wave_band_mesh(0.76, PI, 36)
		_band_mat = EnemyVfxStyle.make_shockwave_material(
			4, Color(0.10, 0.66, 1.0), Color(0.80, 0.97, 1.0), Color(0.01, 0.04, 0.09), 0.2)
		_band_mat.set_shader_parameter("progress", 0.25)
		_band_mat.set_shader_parameter("wave_radius", radius)
		_band_node.material_override = _band_mat
		_band_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_band_node.position = Vector3(0.0, 0.05, 0.0)
		_band_node.scale = Vector3(radius, 1.0, radius)
		add_child(_band_node)

	func set_progress(p: float) -> void:
		_manual = true
		_apply_progress(clampf(p, 0.0, 1.0))

	func cancel() -> void:
		_cancelled = true
		queue_free()

	func _apply_progress(p: float) -> void:
		if _surface_mat != null:
			_surface_mat.set_shader_parameter("progress", clampf(1.0 - p * 0.78, 0.08, 0.95))
			_surface_mat.set_shader_parameter("intensity", 1.15 + p * 0.95)
		if is_instance_valid(_band_node):
			var contract := lerpf(radius, radius * 0.22, p)
			_band_node.scale = Vector3(contract, 1.0, contract)
			_band_node.rotation.y = p * PI * 1.4
		if _band_mat != null:
			_band_mat.set_shader_parameter("progress", clampf(0.18 + p * 0.62, 0.0, 0.95))

	func _physics_process(delta: float) -> void:
		if _cancelled:
			return
		_elapsed += delta
		if not _manual:
			var p := clampf(_elapsed / maxf(duration, 0.05), 0.0, 1.0)
			_apply_progress(p)
			if _elapsed >= duration:
				queue_free()


class TidalEruptionFx extends Node3D:
	var radius := 5.2
	var _elapsed := 0.0
	const DURATION := 0.78
	var _ripple_mat: ShaderMaterial
	var _crest_mat: ShaderMaterial
	var _crest_node: MeshInstance3D

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE

	func _ready() -> void:
		var floor_disk := MeshInstance3D.new()
		floor_disk.mesh = BoonVfxStyle.ground_quad(radius)
		_ripple_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_RIPPLE, {
			"progress": 0.0,
			"deep_color": Color(0.01, 0.12, 0.28, 1.0),
			"crest_color": Color(0.16, 0.78, 1.0, 1.0),
			"foam_color": Color(0.88, 0.98, 1.0, 1.0),
			"intensity": 1.65,
		})
		floor_disk.material_override = _ripple_mat
		floor_disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(floor_disk)

		_crest_node = MeshInstance3D.new()
		_crest_node.mesh = BoonVfxStyle.breaking_crest_ring_mesh(radius * 0.32, 1.45, 40)
		_crest_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SORROW_CREST, {
			"progress": 0.0,
			"deep_color": Color(0.01, 0.10, 0.25, 1.0),
			"mid_color": Color(0.10, 0.64, 0.98, 1.0),
			"crest_silver": Color(0.88, 0.98, 1.0, 1.0),
			"curl_strength": 0.34,
			"intensity": 1.5,
		})
		_crest_node.material_override = _crest_mat
		_crest_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_crest_node)

	func _physics_process(delta: float) -> void:
		_elapsed += delta
		var p := clampf(_elapsed / DURATION, 0.0, 1.0)
		if _ripple_mat != null:
			_ripple_mat.set_shader_parameter("progress", p)
		if _crest_mat != null and is_instance_valid(_crest_node):
			_crest_mat.set_shader_parameter("progress", p)
			var expand := lerpf(0.65, 3.05, p)
			var h_scale := sin(minf(p * 1.4, 1.0) * PI * 0.5) * (1.0 - p * 0.55)
			_crest_node.scale = Vector3(expand, maxf(0.12, h_scale), expand)
		if _elapsed >= DURATION:
			queue_free()


class BastionTetherFx extends Node3D:
	var _beam: MeshInstance3D
	var _core: MeshInstance3D
	var _bead: MeshInstance3D
	var _beam_mat: ShaderMaterial

	func _init() -> void:
		top_level = true
		process_mode = Node.PROCESS_MODE_PAUSABLE

	func _ready() -> void:
		_beam_mat = EnemyVfxStyle.make_status_material(
			2, Color(0.96, 0.46, 0.03), Color(1.0, 0.78, 0.18), 1.12)

		_beam = MeshInstance3D.new()
		_beam.name = "AmberTetherShaft"
		var outer := CylinderMesh.new()
		outer.top_radius = 0.028
		outer.bottom_radius = 0.028
		outer.height = 1.0
		outer.radial_segments = 6
		_beam.mesh = outer
		_beam.rotation.x = PI * 0.5
		_beam.material_override = _beam_mat
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_beam)

		_core = MeshInstance3D.new()
		_core.name = "AmberTetherCore"
		var inner := CylinderMesh.new()
		inner.top_radius = 0.012
		inner.bottom_radius = 0.012
		inner.height = 1.0
		inner.radial_segments = 6
		_core.mesh = inner
		_core.rotation.x = PI * 0.5
		_core.material_override = EnemyVfxStyle.make_status_material(
			2, Color(1.0, 0.66, 0.08), Color(1.0, 0.88, 0.36), 1.32)
		_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_core)

		_bead = MeshInstance3D.new()
		_bead.name = "AmberTetherNode"
		var diamond := SphereMesh.new()
		diamond.radius = 0.085
		diamond.height = 0.22
		diamond.radial_segments = 4
		diamond.rings = 2
		_bead.mesh = diamond
		_bead.rotation.x = PI * 0.5
		_bead.material_override = _beam_mat
		_bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_bead)

	func update_endpoints(from_world: Vector3, to_world: Vector3,
			pulse_phase := 0.0, thickness := 1.0) -> void:
		var delta_vec := to_world - from_world
		var dist := delta_vec.length()
		if dist < 0.05:
			visible = false
			return
		visible = true
		var dir := delta_vec / dist
		var up := Vector3.RIGHT if absf(dir.y) > 0.98 else Vector3.UP
		var x_axis := up.cross(-dir).normalized()
		var y_axis := (-dir).cross(x_axis).normalized()
		global_transform = Transform3D(Basis(x_axis, y_axis, -dir), (from_world + to_world) * 0.5)
		var breath := thickness * (0.90 + 0.16 * sin(pulse_phase * 5.0))
		if is_instance_valid(_beam):
			_beam.scale = Vector3(breath, dist, breath)
		if is_instance_valid(_core):
			_core.scale = Vector3(breath * 0.85, dist, breath * 0.85)
		if is_instance_valid(_bead):
			var slide := sin(pulse_phase * 2.8) * minf(dist * 0.24, 1.2)
			_bead.position = Vector3(0.0, 0.0, slide)
			_bead.rotation = Vector3(PI * 0.5, 0.0, pulse_phase * 2.4)


class GravityPulseFx extends Node3D:
	var radius := 4.5
	var _elapsed := 0.0
	const DURATION := 0.62
	var _stasis_mat: ShaderMaterial
	var _shock_mat: ShaderMaterial
	var _bell_crest: MeshInstance3D

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE

	func _ready() -> void:
		var stasis_disk := MeshInstance3D.new()
		stasis_disk.name = "AmberStasisDisk"
		stasis_disk.mesh = BoonVfxStyle.ground_quad(radius)
		_stasis_mat = BoonVfxStyle.make_material(BoonVfxStyle.SHADER_SLOTH_STASIS, {
			"progress": 0.0,
			"fade": 1.0,
			"mode_dome": 0.0,
			"amber_deep": Color(0.24, 0.12, 0.02, 1.0),
			"amber_gold": Color(0.96, 0.68, 0.16, 1.0),
			"glint_color": Color(1.0, 0.94, 0.72, 1.0),
			"intensity": 1.55,
		})
		stasis_disk.material_override = _stasis_mat
		stasis_disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(stasis_disk)

		var shock := MeshInstance3D.new()
		shock.name = "AmberBellShockwave"
		var plane := PlaneMesh.new()
		plane.size = Vector2(radius * 2.1, radius * 2.1)
		shock.mesh = plane
		_shock_mat = EnemyVfxStyle.make_shockwave_material(
			5, Color(0.96, 0.46, 0.03), Color(1.0, 0.80, 0.22), Color(0.05, 0.025, 0.008), 0.12)
		_shock_mat.set_shader_parameter("progress", 0.0)
		_shock_mat.set_shader_parameter("wave_radius", radius)
		shock.material_override = _shock_mat
		shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shock.position = Vector3(0.0, 0.04, 0.0)
		add_child(shock)

		_bell_crest = MeshInstance3D.new()
		_bell_crest.name = "AmberBellCrest"
		_bell_crest.mesh = EnemyVfxStyle.carved_halo_mesh(
			maxf(0.55, radius * 0.88), maxf(0.70, radius * 0.96), 0.06, 32)
		_bell_crest.material_override = EnemyVfxStyle.make_status_material(
			2, Color(0.96, 0.48, 0.04), Color(1.0, 0.80, 0.22), 1.15)
		_bell_crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bell_crest.position = Vector3(0.0, 0.14, 0.0)
		_bell_crest.scale = Vector3(0.28, 0.85, 0.28)
		add_child(_bell_crest)

	func _physics_process(delta: float) -> void:
		_elapsed += delta
		var p := clampf(_elapsed / DURATION, 0.0, 1.0)
		if _stasis_mat != null:
			_stasis_mat.set_shader_parameter("progress", p)
			_stasis_mat.set_shader_parameter("fade", 1.0 - p)
		if _shock_mat != null:
			_shock_mat.set_shader_parameter("progress", p)
		if is_instance_valid(_bell_crest):
			var ease_p := 1.0 - pow(1.0 - p, 2.2)
			var xz := lerpf(0.28, 1.08, ease_p)
			var y_s := maxf(0.08, (1.0 - p) * 1.15)
			_bell_crest.scale = Vector3(xz, y_s, xz)
			_bell_crest.position.y = lerpf(0.12, 0.56, ease_p)
			_bell_crest.rotation.y = p * 1.4
		if _elapsed >= DURATION:
			queue_free()
