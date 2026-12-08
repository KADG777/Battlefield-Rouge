class_name WeaponAspectVisuals
extends RefCounted
## Non-destructive crystal material skinning and weapon-mounted diegetic gauges
## for M5-2 Weapon Aspects (Original / Pride Platinum Ridge / Sin Crystal Vein).
## Reuses existing first-person crystal weapon models without mutating shared
## resource files, and never touches the global combat overlay.

const META_ORIGINAL_MATS := &"aspect_original_materials"
const ACCENT_NODE_NAME := "AspectCrystalAccent"
const THERMOSTAT_GAUGE_NAME := "AspectThermostatGauge"


static func apply_to_view(view: Node3D, weapon_id: String, aspect_id: String, rank: int = 1) -> void:
	if not is_instance_valid(view):
		return
	var spec := WeaponAspectCatalog.get_spec(aspect_id)
	var meshes: Array[MeshInstance3D] = _collect_weapon_meshes(view)
	_snapshot_original_materials(meshes)
	_clear_accent_nodes(view)

	if spec == null or spec.is_original():
		_restore_original_materials(meshes)
		view.set_meta(&"applied_aspect_id", aspect_id)
		view.set_meta(&"applied_aspect_rank", 1)
		return

	var r := clampi(rank, WeaponAspectCatalog.MIN_RANK, WeaponAspectCatalog.MAX_RANK)
	var rank_t := float(r - 1) / 2.0
	var is_pride := spec.kind == WeaponAspectCatalog.KIND_PRIDE

	var shell_mat := _build_shell_material(spec, is_pride, rank_t)
	var facet_mat := _build_facet_material(spec, is_pride, rank_t)
	var ridge_mat := _build_ridge_material(spec, is_pride, rank_t)
	var core_mat := _build_core_material(spec, is_pride, rank_t)

	for mesh_inst in meshes:
		if mesh_inst.mesh == null:
			continue
		var surf_count := mesh_inst.mesh.get_surface_count()
		for s in surf_count:
			var orig := _original_surface_material(mesh_inst, s)
			var role := _classify_surface(mesh_inst, orig)
			match role:
				&"bore":
					continue
				&"core":
					mesh_inst.set_surface_override_material(s, core_mat)
				&"ridge":
					mesh_inst.set_surface_override_material(s, ridge_mat)
				&"facet":
					mesh_inst.set_surface_override_material(s, facet_mat)
				_:
					mesh_inst.set_surface_override_material(s, shell_mat)

	# Mount restrained faceted crystal inlay ridges directly onto the weapon frame
	_attach_crystal_ridges(view, weapon_id, spec, ridge_mat, core_mat, is_pride, r)

	# Mount diegetic 45%-75% golden-zone gauge on Gatling Thermostat aspect
	if aspect_id == "gatling_thermostat":
		_attach_thermostat_gauge(view)

	view.set_meta(&"applied_aspect_id", aspect_id)
	view.set_meta(&"applied_aspect_rank", r)


static func update_thermostat_gauge(view: Node3D, heat: float, in_zone: bool, overheated: bool) -> void:
	if not is_instance_valid(view):
		return
	var gauge := view.get_node_or_null(THERMOSTAT_GAUGE_NAME) as Node3D
	if gauge == null:
		return
	var needle := gauge.get_node_or_null("Needle") as MeshInstance3D
	var fill := gauge.get_node_or_null("HeatFill") as MeshInstance3D
	var zone_strip := gauge.get_node_or_null("GoldenZoneStrip") as MeshInstance3D
	var clamped := clampf(heat, 0.0, 1.0)
	var track_len := 0.165
	if needle != null:
		needle.position.z = lerpf(track_len * 0.5, -track_len * 0.5, clamped)
		var nmat := needle.material_override as StandardMaterial3D
		if nmat != null:
			if overheated:
				nmat.albedo_color = Color("d9453c")
				nmat.emission = Color("ff4838")
				nmat.emission_energy_multiplier = 2.6
			elif in_zone:
				nmat.albedo_color = Color("f0e2be")
				nmat.emission = Color("dfc184")
				nmat.emission_energy_multiplier = 2.8
			else:
				nmat.albedo_color = Color("86a8c7")
				nmat.emission = Color("5d7e9e")
				nmat.emission_energy_multiplier = 1.1
	if fill != null:
		var fill_len := maxf(0.004, track_len * clamped)
		fill.scale.z = fill_len / track_len
		fill.position.z = track_len * 0.5 - fill_len * 0.5
		var fmat := fill.material_override as StandardMaterial3D
		if fmat != null:
			if overheated:
				fmat.albedo_color = Color("a83c3e")
				fmat.emission = Color("c94440")
				fmat.emission_energy_multiplier = 1.9
			elif in_zone:
				fmat.albedo_color = Color("c2a36e")
				fmat.emission = Color("d8be8a")
				fmat.emission_energy_multiplier = 2.1
			else:
				fmat.albedo_color = Color("3c5570")
				fmat.emission = Color("4f7396")
				fmat.emission_energy_multiplier = 0.85
	if zone_strip != null:
		var zmat := zone_strip.material_override as StandardMaterial3D
		if zmat != null:
			zmat.emission_energy_multiplier = 2.3 if in_zone else 0.75


static func _collect_weapon_meshes(view: Node3D) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for child in view.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null:
			continue
		if _is_ignored_fx_node(mi, view):
			continue
		result.append(mi)
	return result


static func _is_ignored_fx_node(node: Node, root: Node) -> bool:
	var cur: Node = node
	while cur != null and cur != root:
		var n := cur.name
		if n == "Flash" or n == "Muzzle" or n == ACCENT_NODE_NAME or n == THERMOSTAT_GAUGE_NAME:
			return true
		if "Dust" in n or "Flash" in n or "Beam" in n:
			return true
		cur = cur.get_parent()
	return false


static func _snapshot_original_materials(meshes: Array[MeshInstance3D]) -> void:
	for mi in meshes:
		if mi.has_meta(META_ORIGINAL_MATS) or mi.mesh == null:
			continue
		var saved: Array = []
		for s in mi.mesh.get_surface_count():
			saved.append(mi.get_surface_override_material(s))
		mi.set_meta(META_ORIGINAL_MATS, saved)


static func _restore_original_materials(meshes: Array[MeshInstance3D]) -> void:
	for mi in meshes:
		if not mi.has_meta(META_ORIGINAL_MATS) or mi.mesh == null:
			continue
		var saved: Array = mi.get_meta(META_ORIGINAL_MATS)
		for s in mini(saved.size(), mi.mesh.get_surface_count()):
			mi.set_surface_override_material(s, saved[s] as Material)


static func _original_surface_material(mi: MeshInstance3D, surface: int) -> Material:
	if mi.has_meta(META_ORIGINAL_MATS):
		var saved: Array = mi.get_meta(META_ORIGINAL_MATS)
		if surface >= 0 and surface < saved.size() and saved[surface] != null:
			return saved[surface] as Material
	return mi.mesh.surface_get_material(surface)


static func _classify_surface(mi: MeshInstance3D, orig: Material) -> StringName:
	var mat_name := orig.resource_name.to_lower() if orig != null else ""
	var node_name := mi.name.to_lower()
	if "interior" in mat_name or "bore_recess" in node_name:
		return &"bore"
	if "amber_core" in mat_name or "resonant_cyan" in mat_name or "prism_core" in mat_name \
			or "vein" in node_name or "conduit" in node_name or "focusing_lens" in node_name \
			or "suspended_prism" in node_name or "core_crystal" in node_name or "rotary_core_spindle" in node_name:
		return &"core"
	if "gold" in mat_name or "boon_strip" in mat_name or "collar" in node_name or "band" in node_name \
			or "sight" in node_name or "pommel" in node_name or "trigger_blade" in node_name or "focusing_tip" in node_name:
		return &"ridge"
	if "obsidian_facet" in mat_name:
		return &"facet"
	if "obsidian_matte" in mat_name or "obsidian_mineral" in mat_name:
		return &"shell"
	return &"shell"


static func _build_shell_material(spec: WeaponAspectCatalog.AspectSpec, is_pride: bool, _rank_t: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if is_pride:
		# Deep matte dark platinum-obsidian body: crisp chiseled facets, high contrast
		mat.albedo_color = Color(0.085, 0.098, 0.125)
		mat.metallic = 0.42
		mat.roughness = 0.48
		mat.rim_enabled = true
		mat.rim = 0.28
		mat.rim_tint = 0.55
	else:
		# Deep volcanic matte obsidian with restrained domain undertone
		mat.albedo_color = Color(0.062, 0.070, 0.092).lerp(spec.secondary_color * 0.24, 0.34)
		mat.metallic = 0.36
		mat.roughness = 0.48
		mat.rim_enabled = true
		mat.rim = 0.35
		mat.rim_tint = 0.55
	return mat


static func _build_facet_material(spec: WeaponAspectCatalog.AspectSpec, is_pride: bool, _rank_t: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if is_pride:
		# Sleek dark gunmetal-obsidian bevel facets contrasting against matte shell
		mat.albedo_color = Color(0.15, 0.17, 0.21)
		mat.metallic = 0.68
		mat.roughness = 0.24
		mat.rim_enabled = true
		mat.rim = 0.40
		mat.rim_tint = 0.70
	else:
		mat.albedo_color = Color(0.095, 0.11, 0.145).lerp(spec.secondary_color * 0.38, 0.40)
		mat.metallic = 0.58
		mat.roughness = 0.24
		mat.rim_enabled = true
		mat.rim = 0.45
		mat.rim_tint = 0.65
	return mat


static func _build_ridge_material(spec: WeaponAspectCatalog.AspectSpec, is_pride: bool, rank_t: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if is_pride:
		# Brushed platinum-ivory metallic trim (signature Pride Edict accent)
		mat.albedo_color = Color(0.82, 0.80, 0.74)
		mat.metallic = 0.88
		mat.roughness = 0.22
		mat.emission_enabled = true
		mat.emission = Color(0.86, 0.82, 0.70)
		mat.emission_energy_multiplier = 0.22 + 0.16 * rank_t
	else:
		# Burnished dark domain-tinted crystal-alloy trim
		mat.albedo_color = spec.secondary_color.lerp(Color(0.24, 0.26, 0.32), 0.35)
		mat.metallic = 0.76
		mat.roughness = 0.26
		mat.emission_enabled = true
		mat.emission = spec.accent_color
		mat.emission_energy_multiplier = 0.28 + 0.20 * rank_t
	return mat


static func _build_core_material(spec: WeaponAspectCatalog.AspectSpec, is_pride: bool, rank_t: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if is_pride:
		mat.albedo_color = Color(0.92, 0.94, 0.98)
		mat.metallic = 0.25
		mat.roughness = 0.18
		mat.emission_enabled = true
		mat.emission = Color(0.82, 0.90, 1.0)
		mat.emission_energy_multiplier = 1.65 + 0.55 * rank_t
	else:
		mat.albedo_color = spec.accent_color.lightened(0.22)
		mat.metallic = 0.20
		mat.roughness = 0.18
		mat.emission_enabled = true
		mat.emission = spec.accent_color
		mat.emission_energy_multiplier = 1.85 + 0.65 * rank_t
	return mat


static func _clear_accent_nodes(view: Node3D) -> void:
	for node_name in [ACCENT_NODE_NAME, THERMOSTAT_GAUGE_NAME]:
		var existing := view.get_node_or_null(node_name)
		if existing != null:
			view.remove_child(existing)
			existing.queue_free()


static func _attach_crystal_ridges(
	view: Node3D,
	weapon_id: String,
	spec: WeaponAspectCatalog.AspectSpec,
	ridge_mat: StandardMaterial3D,
	core_mat: StandardMaterial3D,
	is_pride: bool,
	rank: int
) -> void:
	var holder := Node3D.new()
	holder.name = ACCENT_NODE_NAME

	# Per-weapon calibrated rail coordinates matching existing first-person weapon proportions
	var rail_len := 0.18
	var rail_y := 0.048
	var rail_x := 0.022
	var rail_z := -0.08
	var pip_y := INF
	match weapon_id:
		"obsidian_pistol":
			rail_len = 0.135
			rail_y = 0.056
			rail_x = 0.017
			rail_z = -0.055
		"rifle":
			rail_len = 0.22
			rail_y = 0.052
			rail_x = 0.028
			rail_z = -0.125
		"shotgun":
			rail_len = 0.24
			rail_y = 0.054
			rail_x = 0.030
			rail_z = -0.12
		"gatling":
			rail_len = 0.20
			rail_y = -0.016
			rail_x = 0.056
			rail_z = -0.115
			pip_y = 0.006
		"laser":
			rail_len = 0.26
			rail_y = 0.056
			rail_x = 0.028
			rail_z = -0.14

	# Left & right beveled crystal ridge rails (sharp prism strips, never rounded tubes)
	for side in [-1.0, 1.0]:
		var strip := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.008, 0.011, rail_len)
		strip.mesh = prism
		strip.material_override = ridge_mat
		strip.position = Vector3(side * rail_x, rail_y, rail_z)
		strip.rotation = Vector3(0.0, 0.0, -side * 0.55)
		holder.add_child(strip)

	# Rank-scaled faceted crystal chevrons along the top spine (1..3 crystal pips)
	var pip_count := clampi(rank, 1, 3)
	var resolved_pip_y := pip_y if is_finite(pip_y) else rail_y + 0.007
	for i in pip_count:
		var pip := MeshInstance3D.new()
		var shard := PrismMesh.new()
		shard.size = Vector3(0.012, 0.015 if is_pride else 0.018, 0.022)
		pip.mesh = shard
		pip.material_override = core_mat
		var offset_z := rail_z + rail_len * 0.24 - float(i) * 0.036
		pip.position = Vector3(0.0, resolved_pip_y, offset_z)
		pip.rotation = Vector3(0.28 if is_pride else -0.32, 0.0, 0.0)
		holder.add_child(pip)

	view.add_child(holder)


static func _attach_thermostat_gauge(view: Node3D) -> void:
	var gauge := Node3D.new()
	gauge.name = THERMOSTAT_GAUGE_NAME
	# Mounted flush along the upper-left chamfer of the low-slung Gatling motor housing
	gauge.position = Vector3(-0.056, -0.014, -0.120)
	gauge.rotation = Vector3(0.0, 0.06, 0.72)

	var track_len := 0.165
	var housing := MeshInstance3D.new()
	var hbox := BoxMesh.new()
	hbox.size = Vector3(0.026, 0.012, track_len + 0.022)
	housing.mesh = hbox
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color("0c0f15")
	hmat.metallic = 0.52
	hmat.roughness = 0.42
	housing.material_override = hmat
	gauge.add_child(housing)

	var track := MeshInstance3D.new()
	var tbox := BoxMesh.new()
	tbox.size = Vector3(0.016, 0.004, track_len)
	track.mesh = tbox
	track.position = Vector3(0.0, 0.0055, 0.0)
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color("06080c")
	tmat.roughness = 0.65
	track.material_override = tmat
	gauge.add_child(track)

	# 45%-75% Golden Zone inlaid crystal band (center = 0.60, span = 0.30)
	var zone_strip := MeshInstance3D.new()
	zone_strip.name = "GoldenZoneStrip"
	var zbox := BoxMesh.new()
	zbox.size = Vector3(0.021, 0.0045, track_len * 0.30)
	zone_strip.mesh = zbox
	zone_strip.position = Vector3(0.0, 0.0062, lerpf(track_len * 0.5, -track_len * 0.5, 0.60))
	var zmat := StandardMaterial3D.new()
	zmat.albedo_color = Color("9c7e4e")
	zmat.metallic = 0.55
	zmat.roughness = 0.25
	zmat.emission_enabled = true
	zmat.emission = Color("c2a36e")
	zmat.emission_energy_multiplier = 0.75
	zone_strip.material_override = zmat
	gauge.add_child(zone_strip)

	# Crisp platinum tick markers at 45% and 75%
	var tick_mat := StandardMaterial3D.new()
	tick_mat.albedo_color = Color("e2dfd6")
	tick_mat.emission_enabled = true
	tick_mat.emission = Color("d8ccb2")
	tick_mat.emission_energy_multiplier = 1.4
	for frac in [0.45, 0.75]:
		var tick := MeshInstance3D.new()
		var tk := BoxMesh.new()
		tk.size = Vector3(0.028, 0.007, 0.003)
		tick.mesh = tk
		tick.position = Vector3(0.0, 0.0075, lerpf(track_len * 0.5, -track_len * 0.5, frac))
		tick.material_override = tick_mat
		gauge.add_child(tick)

	# Heat fill bar
	var fill := MeshInstance3D.new()
	fill.name = "HeatFill"
	var fbox := BoxMesh.new()
	fbox.size = Vector3(0.011, 0.0055, track_len)
	fill.mesh = fbox
	fill.scale.z = 0.02
	fill.position = Vector3(0.0, 0.0072, track_len * 0.49)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color("3c5570")
	fmat.emission_enabled = true
	fmat.emission = Color("4f7396")
	fmat.emission_energy_multiplier = 0.85
	fill.material_override = fmat
	gauge.add_child(fill)

	# Moving faceted crystal needle
	var needle := MeshInstance3D.new()
	needle.name = "Needle"
	var nprism := PrismMesh.new()
	nprism.size = Vector3(0.030, 0.011, 0.009)
	needle.mesh = nprism
	needle.position = Vector3(0.0, 0.012, track_len * 0.5)
	var nmat := StandardMaterial3D.new()
	nmat.albedo_color = Color("86a8c7")
	nmat.emission_enabled = true
	nmat.emission = Color("5d7e9e")
	nmat.emission_energy_multiplier = 1.1
	needle.material_override = nmat
	gauge.add_child(needle)

	view.add_child(gauge)
