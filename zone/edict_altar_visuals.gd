class_name EdictAltarVisuals
extends RefCounted
## Procedural Ultra-1 3D Edict of Perfection Altar for StasisHub.
## Aesthetic: sculpted temple stone + mirror-dark obsidian + brushed dark bronze/gold.
## Supports locked (pre-reconciliation seal bars) and unlocked (rotating astrolabe rings,
## glowing obsidian prism, and 10 live carved edict tally notches) states.


static func _make_mat(albedo: Color, metallic: float, roughness: float,
		emission := Color.BLACK, emission_energy := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func build_altar(parent: Node3D, stone_mat: Material) -> Dictionary:
	var temple_stone: Material = stone_mat if stone_mat != null else _make_mat(Color("dad7cf"), 0.04, 0.86)
	var obsidian_mirror := _make_mat(Color("0d1016"), 0.36, 0.14)
	var obsidian_matte := _make_mat(Color("151a24"), 0.18, 0.42)
	var dark_gold := _make_mat(Color("7d6439"), 0.84, 0.28)
	var dark_steel := _make_mat(Color("343d4d"), 0.72, 0.34)
	var prism_mat := _make_mat(Color("0e1118"), 0.52, 0.10, Color("7a2b2d"), 0.0)
	var ring_outer_mat := _make_mat(Color("7d6439"), 0.86, 0.26, Color("997540"), 0.0)
	var ring_inner_mat := _make_mat(Color("455369"), 0.78, 0.28, Color("5a7a99"), 0.0)
	var seal_mat := _make_mat(Color("252b36"), 0.55, 0.50)

	# 1) Three-tier sculpted octagonal temple stone plinth with dark-gold recessed waist
	_add_cyl(parent, "PlinthBase", 1.28, 1.38, 0.20, 8, Vector3(0.0, 0.10, 0.0), temple_stone)
	_add_cyl(parent, "PlinthStep", 1.06, 1.16, 0.18, 8, Vector3(0.0, 0.29, 0.0), temple_stone)
	_add_cyl(parent, "ObsidianWaist", 0.94, 0.98, 0.10, 8, Vector3(0.0, 0.43, 0.0), obsidian_matte)
	_add_cyl(parent, "GoldTrimRing", 0.96, 0.96, 0.035, 8, Vector3(0.0, 0.48, 0.0), dark_gold)
	_add_cyl(parent, "AltarDeck", 0.90, 0.96, 0.44, 8, Vector3(0.0, 0.71, 0.0), temple_stone)
	_add_cyl(parent, "ObsidianTopPlate", 0.84, 0.86, 0.06, 8, Vector3(0.0, 0.96, 0.0), obsidian_mirror)

	# Four chamfered corner buttress ribs
	for i in 4:
		var ang := PI * 0.25 + float(i) * PI * 0.5
		var rib := _add_box(parent, "Buttress_%d" % i, Vector3(0.16, 0.78, 0.24),
			Vector3(cos(ang) * 0.88, 0.52, sin(ang) * 0.88), temple_stone)
		rib.rotation.y = -ang + PI * 0.5
		var cap := _add_box(parent, "ButtressCap_%d" % i, Vector3(0.18, 0.04, 0.26),
			Vector3(cos(ang) * 0.88, 0.93, sin(ang) * 0.88), dark_gold)
		cap.rotation.y = -ang + PI * 0.5

	# 2) Twin mirror-obsidian monolith steles flanking the central law astrolabe
	for side_i in [-1, 1]:
		var sx := float(side_i) * 0.64
		var wing_stone := _add_box(parent, "SteleStone_%d" % side_i, Vector3(0.36, 1.72, 0.22),
			Vector3(sx, 1.82, -0.22), temple_stone)
		wing_stone.rotation.y = float(side_i) * -0.18
		var wing_obs := _add_box(parent, "SteleObsidian_%d" % side_i, Vector3(0.28, 1.56, 0.06),
			Vector3(sx, 1.82, -0.10), obsidian_mirror)
		wing_obs.rotation.y = float(side_i) * -0.18
		var wing_trim := _add_box(parent, "SteleTrim_%d" % side_i, Vector3(0.30, 0.04, 0.24),
			Vector3(sx, 2.70, -0.22), dark_gold)
		wing_trim.rotation.y = float(side_i) * -0.18

	# Architrave stone lintel crowning the altar
	_add_box(parent, "AltarLintel", Vector3(1.86, 0.16, 0.30), Vector3(0.0, 2.78, -0.22), temple_stone)
	_add_box(parent, "LintelGoldBand", Vector3(1.78, 0.035, 0.32), Vector3(0.0, 2.70, -0.22), dark_gold)
	_add_box(parent, "LintelCrest", Vector3(0.38, 0.18, 0.14), Vector3(0.0, 2.94, -0.22), obsidian_mirror)

	# 10 carved edict tally notches (5 on each obsidian stele face)
	var notch_mats: Array[StandardMaterial3D] = []
	for idx in 10:
		var side := -1.0 if idx < 5 else 1.0
		var row := idx % 5
		var nmat := _make_mat(Color("262d3a"), 0.65, 0.30)
		var notch := _add_box(parent, "EdictNotch_%d" % idx, Vector3(0.18, 0.035, 0.025),
			Vector3(side * 0.63, 1.24 + float(row) * 0.26, -0.065), nmat)
		notch.rotation.y = side * -0.18
		notch_mats.append(nmat)

	# 3) Floating central law astrolabe + obsidian prism
	var core_pivot := Node3D.new()
	core_pivot.name = "LawCorePivot"
	core_pivot.position = Vector3(0.0, 1.78, 0.04)
	parent.add_child(core_pivot)

	var outer_ring := MeshInstance3D.new()
	outer_ring.name = "OuterLawRing"
	var tor_out := TorusMesh.new()
	tor_out.inner_radius = 0.42
	tor_out.outer_radius = 0.47
	tor_out.rings = 10
	tor_out.ring_segments = 28
	outer_ring.mesh = tor_out
	outer_ring.material_override = ring_outer_mat
	core_pivot.add_child(outer_ring)

	var inner_ring := MeshInstance3D.new()
	inner_ring.name = "InnerLawRing"
	var tor_in := TorusMesh.new()
	tor_in.inner_radius = 0.29
	tor_in.outer_radius = 0.33
	tor_in.rings = 8
	tor_in.ring_segments = 24
	inner_ring.mesh = tor_in
	inner_ring.material_override = ring_inner_mat
	inner_ring.rotation_degrees = Vector3(38.0, 22.0, 0.0)
	core_pivot.add_child(inner_ring)

	var prism := MeshInstance3D.new()
	prism.name = "ObsidianPrism"
	var pm := PrismMesh.new()
	pm.size = Vector3(0.24, 0.42, 0.24)
	prism.mesh = pm
	prism.material_override = prism_mat
	core_pivot.add_child(prism)

	var prism_lower := MeshInstance3D.new()
	prism_lower.name = "ObsidianPrismLower"
	prism_lower.mesh = pm
	prism_lower.material_override = prism_mat
	prism_lower.rotation_degrees = Vector3(180.0, 0.0, 0.0)
	prism_lower.position = Vector3(0.0, -0.32, 0.0)
	prism_lower.scale = Vector3(0.82, 0.68, 0.82)
	core_pivot.add_child(prism_lower)

	# 4) Locked-state seal bars (crossed obsidian-steel chains/bars across the core)
	var lock_group := Node3D.new()
	lock_group.name = "LockSealGroup"
	lock_group.position = Vector3(0.0, 1.78, 0.16)
	parent.add_child(lock_group)
	var bar_a := _add_box(lock_group, "SealBarA", Vector3(1.18, 0.065, 0.055), Vector3.ZERO, seal_mat)
	bar_a.rotation_degrees = Vector3(0.0, 0.0, 28.0)
	var bar_b := _add_box(lock_group, "SealBarB", Vector3(1.18, 0.065, 0.055), Vector3.ZERO, seal_mat)
	bar_b.rotation_degrees = Vector3(0.0, 0.0, -28.0)
	_add_box(lock_group, "SealMedallion", Vector3(0.22, 0.26, 0.08), Vector3.ZERO, dark_steel)

	# 5) Subtle architectural OmniLight + 3D engraved title/subtitle plaques
	var light := OmniLight3D.new()
	light.name = "EdictAltarLight"
	light.position = Vector3(0.0, 1.85, 0.48)
	light.light_color = Color("7b8ca3")
	light.light_energy = 0.25
	light.omni_range = 5.5
	parent.add_child(light)

	var title_3d := Label3D.new()
	title_3d.name = "AltarTitle"
	title_3d.text = "完美主义戒律祭坛"
	title_3d.position = Vector3(0.0, 3.48, 0.0)
	title_3d.font_size = 44
	title_3d.pixel_size = 0.0052
	title_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	title_3d.modulate = Color("d8d5cc")
	title_3d.outline_size = 6
	title_3d.outline_modulate = Color("0c0f15")
	parent.add_child(title_3d)

	var subtitle_3d := Label3D.new()
	subtitle_3d.name = "AltarSubtitle"
	subtitle_3d.text = "锁定 · 首次与傲慢和解后解锁"
	subtitle_3d.position = Vector3(0.0, 3.22, 0.0)
	subtitle_3d.font_size = 28
	subtitle_3d.pixel_size = 0.0046
	subtitle_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	subtitle_3d.modulate = Color("8a93a6")
	subtitle_3d.outline_size = 5
	subtitle_3d.outline_modulate = Color("0c0f15")
	parent.add_child(subtitle_3d)

	# Static collision body matching plinth footprint
	var body := StaticBody3D.new()
	body.name = "AltarCollider"
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.24
	shape.height = 2.8
	col.shape = shape
	col.position = Vector3(0.0, 1.4, 0.0)
	body.add_child(col)
	parent.add_child(body)

	return {
		"core_pivot": core_pivot,
		"outer_ring": outer_ring,
		"inner_ring": inner_ring,
		"prism_mat": prism_mat,
		"ring_outer_mat": ring_outer_mat,
		"ring_inner_mat": ring_inner_mat,
		"lock_group": lock_group,
		"notch_mats": notch_mats,
		"light": light,
		"subtitle": subtitle_3d,
		"unlocked": false,
		"total_heat": 0,
	}


static func apply_state(parts: Dictionary, unlocked: bool, total_heat: int, active_count: int, next_tier: int) -> void:
	if parts.is_empty():
		return
	parts["unlocked"] = unlocked
	parts["total_heat"] = total_heat
	var lock_group := parts.get("lock_group") as Node3D
	if is_instance_valid(lock_group):
		lock_group.visible = not unlocked

	var prism_mat := parts.get("prism_mat") as StandardMaterial3D
	var ring_out := parts.get("ring_outer_mat") as StandardMaterial3D
	var ring_in := parts.get("ring_inner_mat") as StandardMaterial3D
	var light := parts.get("light") as OmniLight3D
	var subtitle := parts.get("subtitle") as Label3D

	if not unlocked:
		if prism_mat != null:
			prism_mat.emission_enabled = false
			prism_mat.emission_energy_multiplier = 0.0
		if ring_out != null:
			ring_out.emission_enabled = false
		if ring_in != null:
			ring_in.emission_enabled = false
		if is_instance_valid(light):
			light.light_color = Color("6b768a")
			light.light_energy = 0.22
		if is_instance_valid(subtitle):
			subtitle.text = "已封印 · 首次与傲慢和解后解锁"
			subtitle.modulate = Color("8690a3")
	else:
		var heat_ratio := clampf(float(total_heat) / 16.0, 0.0, 1.0)
		var core_col := Color("506b88").lerp(Color("8f2d30"), heat_ratio)
		if prism_mat != null:
			prism_mat.emission_enabled = true
			prism_mat.emission = core_col
			prism_mat.emission_energy_multiplier = 0.22 + heat_ratio * 0.45
		if ring_out != null:
			ring_out.emission_enabled = true
			ring_out.emission = Color("a6844b")
			ring_out.emission_energy_multiplier = 0.25 + heat_ratio * 0.45
		if ring_in != null:
			ring_in.emission_enabled = true
			ring_in.emission = core_col
			ring_in.emission_energy_multiplier = 0.25 + heat_ratio * 0.55
		if is_instance_valid(light):
			light.light_color = Color("99a8bd").lerp(Color("c95e55"), heat_ratio)
			light.light_energy = 0.65 + heat_ratio * 0.65
		if is_instance_valid(subtitle):
			var tier_str := "16档全清" if next_tier <= 0 else ("下档赏金 Heat %d" % next_tier)
			subtitle.text = "当前 Heat %d  ·  %s" % [total_heat, tier_str]
			subtitle.modulate = Color("d8b985") if total_heat > 0 else Color("a8b9cc")

	var notch_mats: Array = parts.get("notch_mats", [])
	for i in notch_mats.size():
		var nm := notch_mats[i] as StandardMaterial3D
		if nm == null:
			continue
		var lit := unlocked and i < active_count
		nm.albedo_color = Color("a83c3e") if lit else Color("232a36")
		nm.emission_enabled = lit
		if lit:
			nm.emission = Color("b04141")
			nm.emission_energy_multiplier = 0.85


static func update_motion(parts: Dictionary, elapsed: float) -> void:
	if parts.is_empty():
		return
	var unlocked := bool(parts.get("unlocked", false))
	var core := parts.get("core_pivot") as Node3D
	var outer := parts.get("outer_ring") as Node3D
	var inner := parts.get("inner_ring") as Node3D
	if not is_instance_valid(core):
		return
	if not unlocked:
		core.position.y = 1.78
		if is_instance_valid(outer):
			outer.rotation = Vector3(0.18, 0.0, 0.12)
		if is_instance_valid(inner):
			inner.rotation = Vector3(0.55, 0.35, -0.15)
		return
	var total_heat := int(parts.get("total_heat", 0))
	var speed := 0.35 + clampf(float(total_heat) / 16.0, 0.0, 1.0) * 0.55
	core.position.y = 1.78 + 0.045 * sin(elapsed * 1.6)
	if is_instance_valid(outer):
		outer.rotation = Vector3(0.24 * sin(elapsed * 0.7), elapsed * speed, 0.18)
	if is_instance_valid(inner):
		inner.rotation = Vector3(0.65 + elapsed * speed * 0.6, -elapsed * speed * 1.15, 0.22)


static func _add_cyl(parent: Node3D, node_name: String, top_r: float, bottom_r: float, height: float,
		sides: int, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = sides
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
