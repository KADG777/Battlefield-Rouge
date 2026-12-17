class_name WeaponAspectVFX
extends RefCounted
## Faceted matte-obsidian & crystal 3D VFX for M5-2 Weapon Aspects.
## Strict visual discipline: carved hexagonal/octagonal prisms, beveled rings,
## and sharp refraction beams — zero plastic spheres or plain neon capsules.


class PrismRefractorTower extends Node3D:
	## 6-second Platinum Prism Tower for Laser Aspect 2 ("律令·折射塔").
	## Erected on PULSE (C-key) landing point; when struck by the primary laser beam,
	## refracts 360 degrees into 3 / 4 / 5 homing tracking lasers hitting arena enemies.
	signal expired(tower: PrismRefractorTower)

	const LIFETIME := 6.0
	const REFRACT_RANGE := 26.0
	const SPLIT_DAMAGE_SCALE := 0.85
	const CRYSTAL_CORE_HEIGHT := 1.42

	var remaining := LIFETIME
	var shooter: Node
	var receptor: StaticBody3D
	var active_beam_targets: Array[Node3D] = []
	var total_split_hits := 0
	var _refracting_timer := 0.0
	var _spin_angle := 0.0
	var _spire_mesh: MeshInstance3D
	var _outer_ring: Node3D
	var _inner_ring: Node3D
	var _core_mat: StandardMaterial3D
	var _beam_pool: Array[Dictionary] = []
	var _beam_holder: Node3D
	var _core_light: OmniLight3D

	func _ready() -> void:
		name = "PrismRefractorTower"
		_build_geometry()
		_build_receptor()
		_beam_holder = Node3D.new()
		_beam_holder.name = "RefractedBeams"
		add_child(_beam_holder)

	func core_global_position() -> Vector3:
		return global_position + Vector3.UP * CRYSTAL_CORE_HEIGHT

	func is_refracting() -> bool:
		return _refracting_timer > 0.0

	func _build_geometry() -> void:
		# 1. Carved matte-obsidian hexagonal plinth base
		var plinth_mat := StandardMaterial3D.new()
		plinth_mat.albedo_color = Color("0d1016")
		plinth_mat.metallic = 0.48
		plinth_mat.roughness = 0.36
		plinth_mat.rim_enabled = true
		plinth_mat.rim = 0.35

		var plinth := MeshInstance3D.new()
		var hex_base := CylinderMesh.new()
		hex_base.top_radius = 0.44
		hex_base.bottom_radius = 0.62
		hex_base.height = 0.32
		hex_base.radial_segments = 6
		plinth.mesh = hex_base
		plinth.material_override = plinth_mat
		plinth.position = Vector3(0.0, 0.16, 0.0)
		add_child(plinth)

		# Chamfered platinum collar on plinth
		var trim_mat := StandardMaterial3D.new()
		trim_mat.albedo_color = Color("d8d4c8")
		trim_mat.metallic = 0.82
		trim_mat.roughness = 0.22
		trim_mat.emission_enabled = true
		trim_mat.emission = Color("e5dec9")
		trim_mat.emission_energy_multiplier = 0.65

		var collar := MeshInstance3D.new()
		var hex_collar := CylinderMesh.new()
		hex_collar.top_radius = 0.32
		hex_collar.bottom_radius = 0.46
		hex_collar.height = 0.10
		hex_collar.radial_segments = 6
		collar.mesh = hex_collar
		collar.material_override = trim_mat
		collar.position = Vector3(0.0, 0.36, 0.0)
		add_child(collar)

		# Ground hexagonal refraction rune border (6 crisp bevel bars)
		for i in 6:
			var angle := float(i) * TAU / 6.0
			var bar := MeshInstance3D.new()
			var bmesh := BoxMesh.new()
			bmesh.size = Vector3(0.86, 0.022, 0.045)
			bar.mesh = bmesh
			bar.material_override = trim_mat
			bar.position = Vector3(cos(angle) * 0.78, 0.02, sin(angle) * 0.78)
			bar.rotation.y = -angle + PI * 0.5
			add_child(bar)

		# 2. Floating cut octagonal platinum-crystal prism spire (upper + lower inverted facets)
		_core_mat = StandardMaterial3D.new()
		_core_mat.albedo_color = Color(0.32, 0.76, 0.96, 0.90)
		_core_mat.metallic = 0.52
		_core_mat.roughness = 0.14
		_core_mat.emission_enabled = true
		_core_mat.emission = Color("64c2f0")
		_core_mat.emission_energy_multiplier = 1.55
		_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

		var spire_root := Node3D.new()
		spire_root.position = Vector3(0.0, CRYSTAL_CORE_HEIGHT, 0.0)
		add_child(spire_root)

		_spire_mesh = MeshInstance3D.new()
		var upper := CylinderMesh.new()
		upper.top_radius = 0.03
		upper.bottom_radius = 0.28
		upper.height = 1.15
		upper.radial_segments = 8
		_spire_mesh.mesh = upper
		_spire_mesh.material_override = _core_mat
		_spire_mesh.position = Vector3(0.0, 0.50, 0.0)
		spire_root.add_child(_spire_mesh)

		var lower := MeshInstance3D.new()
		var low_mesh := CylinderMesh.new()
		low_mesh.top_radius = 0.28
		low_mesh.bottom_radius = 0.03
		low_mesh.height = 0.80
		low_mesh.radial_segments = 8
		lower.mesh = low_mesh
		lower.material_override = _core_mat
		lower.position = Vector3(0.0, -0.46, 0.0)
		_spire_mesh.add_child(lower)

		# 4 surrounding sharp vertical matte-obsidian refraction fins framing the glowing crystal
		for i in 4:
			var a := float(i) * PI * 0.5 + PI * 0.25
			var fin := MeshInstance3D.new()
			var fmesh := PrismMesh.new()
			fmesh.size = Vector3(0.14, 1.38, 0.06)
			fin.mesh = fmesh
			fin.material_override = plinth_mat
			fin.position = Vector3(cos(a) * 0.39, -0.05, sin(a) * 0.39)
			fin.rotation = Vector3(0.0, -a + PI * 0.5, 0.0)
			_spire_mesh.add_child(fin)

		# 3. Counter-rotating beveled hexagonal platinum rings around core
		_outer_ring = _build_faceted_ring(0.56, 0.032, 6, trim_mat)
		_outer_ring.position = Vector3(0.0, CRYSTAL_CORE_HEIGHT, 0.0)
		add_child(_outer_ring)

		_inner_ring = _build_faceted_ring(0.41, 0.024, 6, _core_mat)
		_inner_ring.position = Vector3(0.0, CRYSTAL_CORE_HEIGHT, 0.0)
		_inner_ring.rotation.x = 0.45
		add_child(_inner_ring)

		# Subtle restrained point light for platinum crystal luminance
		_core_light = OmniLight3D.new()
		_core_light.position = Vector3(0.0, CRYSTAL_CORE_HEIGHT, 0.0)
		_core_light.light_color = Color("dde6f2")
		_core_light.light_energy = 1.6
		_core_light.omni_range = 7.5
		add_child(_core_light)

	func _build_faceted_ring(radius: float, thickness: float, sides: int, mat: Material) -> Node3D:
		var ring := Node3D.new()
		var seg_len := 2.0 * radius * tan(PI / float(sides)) * 1.03
		for i in sides:
			var angle := float(i) * TAU / float(sides)
			var seg := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(seg_len, thickness, thickness)
			seg.mesh = b
			seg.material_override = mat
			seg.position = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
			seg.rotation.y = -angle + PI * 0.5
			ring.add_child(seg)
		return ring

	func _build_receptor() -> void:
		receptor = StaticBody3D.new()
		receptor.name = "PrismReceptor"
		receptor.collision_layer = CollisionLayers.HITBOXES
		receptor.collision_mask = CollisionLayers.WORLD & 0
		receptor.set_meta(&"prism_refractor_tower", self)
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.58
		cyl.height = 2.15
		shape.shape = cyl
		shape.position = Vector3(0.0, 1.15, 0.0)
		receptor.add_child(shape)
		add_child(receptor)

	func notify_beam_hit(
		delta: float,
		beam_dps_base: float,
		ramp_scale: float,
		beam_heat: float,
		p_shooter: Node,
		weapon: Weapon,
		split_count: int,
		fx_tick: bool
	) -> Array[Node3D]:
		_refracting_timer = 0.14
		var core_pos := core_global_position()
		var targets := _find_targets(core_pos, p_shooter, maxi(split_count, 1))
		active_beam_targets = targets
		_ensure_beam_pool(maxi(split_count, 1))

		var per_target_dmg := beam_dps_base * delta * ramp_scale * SPLIT_DAMAGE_SCALE
		var beam_color := Color("3caeff").lerp(Color("a2e6ff"), beam_heat)
		var effects_parent := weapon._effects_parent() if is_instance_valid(weapon) else get_parent()

		for i in _beam_pool.size():
			var entry: Dictionary = _beam_pool[i]
			var root_n := entry["root"] as Node3D
			if i >= targets.size():
				root_n.visible = false
				continue
			var enemy := targets[i]
			var aim_point := _target_aim_point(enemy)
			_position_split_beam(entry, core_pos, aim_point, beam_color, beam_heat)
			root_n.visible = true

			var hitbox := _primary_hitbox_of(enemy)
			if hitbox != null and per_target_dmg > 0.0:
				var dir := (aim_point - core_pos).normalized()
				var ctx := {
					"kind": &"gun",
					"tag": &"prism_refraction",
					"proc_depth": 1,
					"source": p_shooter,
					"target": enemy,
					"health": hitbox.health,
					"hitbox": hitbox,
					"position": aim_point,
					"direction": dir,
					"damage": per_target_dmg,
					"base_damage": per_target_dmg,
					"body_part": hitbox.body_part,
					"critical": false,
					"critical_multiplier": 1.0,
					"cancelled": false,
					"damage_scaled": true,
					"beam": true,
					"prism_split_beam": true,
				}
				if is_instance_valid(weapon):
					weapon._boon(&"hit_before", ctx)
				var hp_before := hitbox.health.health if hitbox.health != null else 0.0
				var dealt := 0.0 if ctx.cancelled else hitbox.apply_hit_at(maxf(float(ctx.damage), 0.0), p_shooter, aim_point, dir, false, ctx)
				ctx.dealt = minf(dealt, hp_before)
				ctx.killed = hitbox.health != null and hitbox.health.is_dead()
				if is_instance_valid(weapon):
					weapon._boon(&"hit_after", ctx)
				if dealt > 0.0:
					total_split_hits += 1
					if fx_tick and is_instance_valid(effects_parent):
						Weapon.CRYSTAL_IMPACT.spawn(effects_parent, aim_point, -dir, false)
					if is_instance_valid(weapon) and (fx_tick or ctx.killed):
						weapon.hit_landed.emit(false, ctx.killed)
		return targets

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		remaining -= delta
		if remaining <= 0.0:
			_hide_all_beams()
			expired.emit(self)
			queue_free()
			return

		var active := _refracting_timer > 0.0
		if _refracting_timer > 0.0:
			_refracting_timer = maxf(_refracting_timer - delta, 0.0)
			if _refracting_timer <= 0.0:
				active_beam_targets.clear()
				_hide_all_beams()

		var spin_speed := 3.6 if active else 0.95
		_spin_angle += delta * spin_speed
		if is_instance_valid(_spire_mesh):
			_spire_mesh.rotation.y = _spin_angle * 0.65
			_spire_mesh.position.y = 0.46 + sin(_spin_angle * 1.4) * 0.045
		if is_instance_valid(_outer_ring):
			_outer_ring.rotation.y = _spin_angle
			_outer_ring.rotation.x = sin(_spin_angle * 0.5) * 0.22
		if is_instance_valid(_inner_ring):
			_inner_ring.rotation.y = -_spin_angle * 1.35
			_inner_ring.rotation.z = cos(_spin_angle * 0.7) * 0.35
		if _core_mat != null:
			var target_energy := 3.4 if active else 1.5
			_core_mat.emission_energy_multiplier = lerpf(_core_mat.emission_energy_multiplier, target_energy, minf(delta * 14.0, 1.0))
		if is_instance_valid(_core_light):
			_core_light.light_energy = lerpf(_core_light.light_energy, 3.8 if active else 1.5, minf(delta * 12.0, 1.0))
		if remaining < 0.45:
			var fade := clampf(remaining / 0.45, 0.0, 1.0)
			scale = Vector3(1.0, maxf(fade, 0.05), 1.0)

	func _ensure_beam_pool(count: int) -> void:
		while _beam_pool.size() < count:
			var root_n := Node3D.new()
			root_n.visible = false
			var outer := MeshInstance3D.new()
			var om := CylinderMesh.new()
			om.top_radius = 0.042
			om.bottom_radius = 0.042
			om.height = 1.0
			om.radial_segments = 6
			om.cap_top = false
			om.cap_bottom = false
			outer.mesh = om
			outer.rotation_degrees.x = 90.0
			var omat := WeaponVFXStyle.make_beam_material(1.0)
			omat.set_shader_parameter("cold_char", Color(0.015, 0.05, 0.14, 1.0))
			omat.set_shader_parameter("cold_outer", Color(0.24, 0.68, 1.0, 1.0))
			omat.set_shader_parameter("cold_mid", Color(0.64, 0.90, 1.0, 1.0))
			omat.set_shader_parameter("hot_char", Color(0.03, 0.09, 0.20, 1.0))
			omat.set_shader_parameter("hot_outer", Color(0.42, 0.80, 1.0, 1.0))
			omat.set_shader_parameter("hot_mid", Color(0.84, 0.96, 1.0, 1.0))
			omat.set_shader_parameter("core_color", Color(0.95, 0.99, 1.0, 1.0))
			outer.material_override = omat
			root_n.add_child(outer)

			var core := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.017
			cm.bottom_radius = 0.017
			cm.height = 1.0
			cm.radial_segments = 6
			cm.cap_top = false
			cm.cap_bottom = false
			core.mesh = cm
			core.rotation_degrees.x = 90.0
			var cmat := WeaponVFXStyle.make_beam_material(0.0)
			cmat.set_shader_parameter("cold_outer", Color(0.40, 0.82, 1.0, 1.0))
			cmat.set_shader_parameter("cold_mid", Color(0.78, 0.95, 1.0, 1.0))
			cmat.set_shader_parameter("hot_outer", Color(0.55, 0.88, 1.0, 1.0))
			cmat.set_shader_parameter("hot_mid", Color(0.90, 0.98, 1.0, 1.0))
			cmat.set_shader_parameter("core_color", Color(1.0, 0.99, 0.96, 1.0))
			core.material_override = cmat
			root_n.add_child(core)

			# Faceted diamond flare at target impact point
			var tip := MeshInstance3D.new()
			var tm := PrismMesh.new()
			tm.size = Vector3(0.22, 0.22, 0.22)
			tip.mesh = tm
			tip.material_override = cmat
			root_n.add_child(tip)

			_beam_holder.add_child(root_n)
			_beam_pool.append({"root": root_n, "outer": outer, "core": core, "tip": tip, "omat": omat, "cmat": cmat})

	func _position_split_beam(entry: Dictionary, from_pos: Vector3, to_pos: Vector3, tint: Color, heat: float) -> void:
		var root_n := entry["root"] as Node3D
		var outer := entry["outer"] as MeshInstance3D
		var core := entry["core"] as MeshInstance3D
		var tip := entry["tip"] as MeshInstance3D
		var omat := entry["omat"] as ShaderMaterial
		var cmat := entry["cmat"] as ShaderMaterial
		var vec := to_pos - from_pos
		var length := maxf(vec.length(), 0.05)
		var dir := vec / length
		var mid := from_pos + dir * (length * 0.5)
		var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
		root_n.global_transform = Transform3D(Basis.looking_at(dir, up), mid)
		var width := lerpf(1.0, 1.45, heat)
		outer.scale = Vector3(width, length, width)
		core.scale = Vector3(width, length, width)
		tip.position = Vector3(0.0, 0.0, -length * 0.5)
		tip.rotation.z = _spin_angle * 2.4
		var char_c := Color(tint.r * 0.08, tint.g * 0.12, tint.b * 0.22, 1.0)
		var outer_c := Color(tint.r, tint.g, tint.b, 1.0)
		var mid_c := tint.lerp(Color(0.92, 0.98, 1.0), 0.45)
		var clamped_len := clampf(length, 0.1, 120.0)
		if omat != null:
			omat.set_shader_parameter("cold_char", char_c)
			omat.set_shader_parameter("cold_outer", outer_c)
			omat.set_shader_parameter("cold_mid", mid_c)
			omat.set_shader_parameter("hot_char", char_c)
			omat.set_shader_parameter("hot_outer", outer_c)
			omat.set_shader_parameter("hot_mid", mid_c)
			omat.set_shader_parameter("heat", clampf(heat, 0.0, 1.0))
			omat.set_shader_parameter("beam_length", clamped_len)
		if cmat != null:
			cmat.set_shader_parameter("cold_outer", outer_c)
			cmat.set_shader_parameter("cold_mid", mid_c)
			cmat.set_shader_parameter("hot_outer", outer_c)
			cmat.set_shader_parameter("hot_mid", mid_c)
			cmat.set_shader_parameter("heat", clampf(heat, 0.0, 1.0))
			cmat.set_shader_parameter("beam_length", clamped_len)

	func _hide_all_beams() -> void:
		for entry in _beam_pool:
			var r := entry["root"] as Node3D
			if is_instance_valid(r):
				r.visible = false

	func _find_targets(core_pos: Vector3, p_shooter: Node, max_count: int) -> Array[Node3D]:
		var shooter_team: int = int(p_shooter.team) if (is_instance_valid(p_shooter) and "team" in p_shooter) else 0
		var candidates: Array[Dictionary] = []
		var seen: Dictionary = {}
		var root := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
		for node in root.find_children("*", "Health", true, false):
			var h := node as Health
			if h == null or h.is_dead() or h.team == shooter_team:
				continue
			var owner_n := h.get_parent() as Node3D
			if owner_n == null or owner_n == p_shooter:
				continue
			var oid := owner_n.get_instance_id()
			if seen.has(oid):
				continue
			var dist := core_pos.distance_to(_target_aim_point(owner_n))
			if dist > REFRACT_RANGE:
				continue
			seen[oid] = true
			candidates.append({"node": owner_n, "dist": dist, "id": oid})
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var da := float(a["dist"])
			var db := float(b["dist"])
			if not is_equal_approx(da, db):
				return da < db
			return int(a["id"]) < int(b["id"])
		)
		var out: Array[Node3D] = []
		for i in mini(max_count, candidates.size()):
			out.append(candidates[i]["node"] as Node3D)
		return out

	func _target_aim_point(enemy: Node3D) -> Vector3:
		var hb := _primary_hitbox_of(enemy)
		if hb != null:
			return hb.global_position
		return enemy.global_position + Vector3.UP * 1.1

	func _primary_hitbox_of(enemy: Node3D) -> Hitbox:
		var fallback: Hitbox = null
		for child in enemy.find_children("*", "Hitbox", true, false):
			var hb := child as Hitbox
			if hb != null and hb.health != null and not hb.health.is_dead():
				if hb.body_part == Hitbox.BodyPart.BODY:
					return hb
				if fallback == null:
					fallback = hb
		return fallback


class ExpandingVFX extends Node3D:
	var duration := 0.4
	var elapsed := 0.0
	var start_scale := Vector3.ONE
	var end_scale := Vector3.ONE
	var drift_velocity := Vector3.ZERO
	var spin_y := 0.0
	var materials: Array[StandardMaterial3D] = []
	var base_alphas: Array[float] = []
	var shader_materials: Array[ShaderMaterial] = []

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		elapsed += delta
		var t := clampf(elapsed / maxf(duration, 0.01), 0.0, 1.0)
		var ease_t := 1.0 - pow(1.0 - t, 2.4)
		scale = start_scale.lerp(end_scale, ease_t)
		global_position += drift_velocity * delta
		if absf(spin_y) > 0.001:
			rotate_y(spin_y * delta)
		var fade := 1.0 - t * t
		for i in materials.size():
			var m := materials[i]
			if m != null:
				m.albedo_color.a = base_alphas[i] * fade
		for sm in shader_materials:
			if sm != null:
				sm.set_shader_parameter("progress", clampf(0.12 + t * 0.88, 0.0, 1.0))
				sm.set_shader_parameter("opacity", fade)
		if elapsed >= duration:
			queue_free()


class CalibrationMarkVFX extends Node3D:
	## Rotating platinum diamond reticle ring for Shotgun Aspect 2 ("律令·审判锤").
	var target: Node3D
	var _spin := 0.0

	func _ready() -> void:
		name = "JudgmentCalibrationMark"
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("e5dec9")
		mat.metallic = 0.72
		mat.roughness = 0.2
		mat.emission_enabled = true
		mat.emission = Color("f0e6cc")
		mat.emission_energy_multiplier = 2.0

		for i in 4:
			var angle := float(i) * PI * 0.5
			var chevron := MeshInstance3D.new()
			var prism := PrismMesh.new()
			prism.size = Vector3(0.28, 0.08, 0.05)
			chevron.mesh = prism
			chevron.material_override = mat
			chevron.position = Vector3(cos(angle) * 0.62, 0.0, sin(angle) * 0.62)
			chevron.rotation = Vector3(0.0, -angle + PI * 0.5, 0.0)
			add_child(chevron)

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		if not is_instance_valid(target):
			queue_free()
			return
		_spin += delta * 2.4
		global_position = target.global_position + Vector3.UP * 1.25
		rotation.y = _spin


static func spawn_stasis_shockwave(parent: Node, origin: Vector3, forward: Vector3, range_m: float = 3.0) -> Node3D:
	if not is_instance_valid(parent):
		return null
	var p := WeaponVFXStyle.params()
	var fx := ExpandingVFX.new()
	fx.name = "ShotgunStasisWave"
	fx.duration = 0.38
	fx.start_scale = Vector3(0.65, 0.72, 0.65)
	fx.end_scale = Vector3(1.45, 1.15, 1.45)
	var flat_fwd := Vector3(forward.x, 0.0, forward.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3.FORWARD
	flat_fwd = flat_fwd.normalized()
	fx.drift_velocity = flat_fwd * (range_m * 1.45)

	# 1. Ground-hugging refracting stasis prism wave ring (replaces flat cyan paper triangles!)
	var wave_mat := WeaponVFXStyle.make_impact_burst_material(
		Color(0.16, 0.56, 0.96), Color(0.38, 0.92, 1.0), Color(0.95, 0.99, 1.0),
		1.0, float(p["impact_hdr"]) * 0.95, false, 3.4
	)
	wave_mat.set_shader_parameter("progress", 0.24)
	wave_mat.set_shader_parameter("ring_thickness", 0.16)
	fx.shader_materials.append(wave_mat)

	var wave_disc := MeshInstance3D.new()
	wave_disc.mesh = WeaponVFXStyle.unit_quad_mesh()
	wave_disc.rotation.x = -PI * 0.5
	wave_disc.position = Vector3(0.0, 0.08, -0.55)
	wave_disc.scale = Vector3.ONE * 2.1
	wave_disc.material_override = wave_mat
	wave_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(wave_disc)

	# 2. Vertical refracting stasis crescent arc + cleaved obsidian-ice crystal blades
	var shard_mat := WeaponVFXStyle.make_crystal_shard_material(
		Color(0.34, 0.90, 1.0), Color(0.84, 0.98, 1.0), Color(0.03, 0.06, 0.10, 1.0), 1.45, "stasis_blade"
	)
	var streak_mat := WeaponVFXStyle.make_ballistic_material(
		Color(0.32, 0.88, 1.0), float(p["impact_hdr"]) * 0.95, 0.0, 1.15, 0.72, "stasis_wake"
	)
	for i in 5:
		var angle := lerpf(-0.62, 0.62, float(i) / 4.0)
		var shard := MeshInstance3D.new()
		shard.mesh = WeaponVFXStyle.obsidian_shard_mesh(i % 3)
		shard.material_override = shard_mat
		var h_mul := 1.0 - absf(float(i) - 2.0) * 0.16
		shard.position = Vector3(sin(angle) * 1.15, 0.18 * h_mul, -cos(angle) * 1.15)
		shard.rotation = Vector3(0.32, -angle, angle * 0.25)
		shard.scale = Vector3(0.20, 0.62 * h_mul, 0.16)
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx.add_child(shard)

		var wake := MeshInstance3D.new()
		wake.mesh = WeaponVFXStyle.cross_streak_mesh()
		wake.material_override = streak_mat
		wake.position = shard.position + Vector3(0.0, 0.08, 0.28)
		wake.rotation = Vector3(0.0, -angle, 0.0)
		wake.scale = Vector3(0.14, 0.14, 0.85 * h_mul)
		wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx.add_child(wake)

	parent.add_child(fx)
	fx.global_position = origin + flat_fwd * 0.55
	fx.look_at(fx.global_position + flat_fwd, Vector3.UP)
	return fx


static func spawn_tide_curtain(parent: Node, center: Vector3, radius_m: float = 6.0) -> Node3D:
	if not is_instance_valid(parent):
		return null
	var p := WeaponVFXStyle.params()
	var fx := ExpandingVFX.new()
	fx.name = "GatlingTideCurtain"
	fx.duration = 0.52
	fx.start_scale = Vector3(0.32, 0.65, 0.32)
	fx.end_scale = Vector3(radius_m, 1.0, radius_m)
	fx.spin_y = 0.9

	var ring_mat := WeaponVFXStyle.make_impact_burst_material(
		Color(0.14, 0.48, 0.96), Color(0.38, 0.88, 1.0), Color(0.95, 0.99, 1.0),
		1.0, float(p["impact_hdr"]) * 0.95, false, 6.2
	)
	ring_mat.set_shader_parameter("progress", 0.18)
	ring_mat.set_shader_parameter("ring_thickness", 0.14)
	fx.shader_materials.append(ring_mat)

	var disc := MeshInstance3D.new()
	disc.mesh = WeaponVFXStyle.unit_quad_mesh()
	disc.rotation.x = -PI * 0.5
	disc.position = Vector3(0.0, 0.06, 0.0)
	disc.scale = Vector3.ONE * 2.15
	disc.material_override = ring_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(disc)

	var dome_mat := WeaponVFXStyle.make_impact_burst_material(
		Color(0.14, 0.50, 0.96), Color(0.46, 0.90, 1.0), Color(0.96, 0.99, 1.0),
		3.0, float(p["impact_hdr"]) * 0.72, false, 9.1
	)
	dome_mat.set_shader_parameter("progress", 0.16)
	fx.shader_materials.append(dome_mat)
	var wall := MeshInstance3D.new()
	wall.mesh = WeaponVFXStyle.energy_dome_mesh()
	wall.scale = Vector3(1.0, 0.38, 1.0)
	wall.position = Vector3(0.0, 0.12, 0.0)
	wall.material_override = dome_mat
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(wall)

	parent.add_child(fx)
	fx.global_position = center
	return fx


static func spawn_ember_slam_blast(parent: Node, position: Vector3, radius_m: float = 4.2) -> Node3D:
	if not is_instance_valid(parent):
		return null
	var p := WeaponVFXStyle.params()
	var fx := ExpandingVFX.new()
	fx.name = "RifleEmberSlamBlast"
	fx.duration = 0.42
	fx.start_scale = Vector3(0.42, 0.42, 0.42)
	fx.end_scale = Vector3(radius_m, radius_m * 0.65, radius_m)
	fx.spin_y = 1.2

	var ring_mat := WeaponVFXStyle.make_impact_burst_material(
		Color(1.0, 0.28, 0.08), Color(1.0, 0.72, 0.22), Color(1.0, 0.97, 0.88),
		1.0, float(p["impact_hdr"]) * 1.15, false, 4.7
	)
	ring_mat.set_shader_parameter("progress", 0.16)
	fx.shader_materials.append(ring_mat)

	var disc := MeshInstance3D.new()
	disc.mesh = WeaponVFXStyle.unit_quad_mesh()
	disc.rotation.x = -PI * 0.5
	disc.position = Vector3(0.0, 0.08, 0.0)
	disc.scale = Vector3.ONE * 2.0
	disc.material_override = ring_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(disc)

	var shard_mat := WeaponVFXStyle.make_crystal_shard_material(
		Color(1.0, 0.44, 0.12), Color(1.0, 0.84, 0.34), Color(0.04, 0.025, 0.02, 1.0), 1.65, "ember_slam"
	)
	for i in 8:
		var angle := float(i) * TAU / 8.0
		var spike := MeshInstance3D.new()
		spike.mesh = WeaponVFXStyle.obsidian_shard_mesh(i % 3)
		spike.material_override = shard_mat
		spike.position = Vector3(cos(angle) * 0.52, 0.22, sin(angle) * 0.52)
		spike.rotation = Vector3(0.55, -angle + PI * 0.5, 0.0)
		spike.scale = Vector3(0.24, 0.72, 0.18)
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx.add_child(spike)

	parent.add_child(fx)
	fx.global_position = position
	return fx
