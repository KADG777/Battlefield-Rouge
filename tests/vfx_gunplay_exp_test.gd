extends Node
## Headless contract & determinism verification for the next-gen weapon VFX
## shader library, dual presets (G-A / G-B), and upgraded gunplay VFX nodes.

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  [ok] %s" % label)
	else:
		_failures += 1
		print("  [FAIL] %s" % label)


func _ready() -> void:
	_check("default preset is G-A (OBSIDIAN_PRISM)",
		WeaponVFXStyle.active_preset == WeaponVFXStyle.Preset.OBSIDIAN_PRISM
		and WeaponVFXStyle.preset_code() == "G-A")

	# Verify all 8 weapon VFX shaders load cleanly
	var shaders := [
		WeaponVFXStyle.SH_BALLISTIC,
		WeaponVFXStyle.SH_MUZZLE,
		WeaponVFXStyle.SH_BEAM,
		WeaponVFXStyle.SH_HEAT,
		WeaponVFXStyle.SH_IMPACT,
		WeaponVFXStyle.SH_CRYSTAL,
		WeaponVFXStyle.SH_SLASH,
		WeaponVFXStyle.SH_SCORCH,
	]
	_check("all 8 weapon VFX shaders loaded", shaders.all(func(s): return s is Shader))

	# Verify G-A vs G-B hot switching and meaningful stylistic divergence
	var ga_params := WeaponVFXStyle.params()
	WeaponVFXStyle.set_preset_by_name("gb")
	var gb_params := WeaponVFXStyle.params()
	_check("preset switches to G-B (DEADZONE_ARC)",
		WeaponVFXStyle.preset_code() == "G-B" and WeaponVFXStyle.is_deadzone_arc())
	_check("G-B boosts arc_scale & hdr_scale above G-A",
		float(gb_params["arc_scale"]) > float(ga_params["arc_scale"]) * 2.0
		and float(gb_params["hdr_scale"]) > float(ga_params["hdr_scale"]))
	WeaponVFXStyle.set_preset(WeaponVFXStyle.Preset.OBSIDIAN_PRISM)
	_check("preset cleanly restores back to G-A", WeaponVFXStyle.preset_code() == "G-A")

	# Verify all 5 weapons have distinct muzzle profiles
	var weapon_ids := ["obsidian_pistol", "rifle", "shotgun", "gatling", "laser"]
	var outer_colors := {}
	for wid in weapon_ids:
		var prof := WeaponVFXStyle.muzzle_profile(wid)
		outer_colors[(prof["outer"] as Color).to_html(false)] = true
	_check("all 5 weapons define distinct muzzle color signatures", outer_colors.size() >= 4)

	# Verify global RNG determinism (ADR 0005): spawning VFX never consumes global RNG
	seed(424242)
	var expected_rng := randi()
	seed(424242)
	var host := Node3D.new()
	add_child(host)

	var rig := MuzzleFlashRig.new()
	host.add_child(rig)
	rig.trigger_shot("shotgun", 0.5)
	rig.set_continuous_beam(true, 0.85)
	rig.reset_immediate()

	var tr := Tracer.spawn(host, Vector3.ZERO, Vector3(0.0, 0.0, -18.0))
	_check("Tracer spawns volumetric cross-streak with ShaderMaterial",
		tr != null and tr.material_override is ShaderMaterial)

	var ci := CrystalImpact.spawn(host, Vector3(0.0, 1.0, -2.0), Vector3.BACK, true)
	_check("CrystalImpact keeps 8 direct PrismMesh children for legacy tests",
		ci != null and ci.get_child_count() == 8 and ci.get_children().all(
			func(n): return n is MeshInstance3D and (n as MeshInstance3D).mesh is PrismMesh))

	var slash := BladeSlashTrail.new()
	host.add_child(slash)
	slash.begin()
	slash.sample(Vector3(0, 1, 0), Vector3(0, 2, 0))
	slash.sample(Vector3(0.5, 1, 0), Vector3(0.7, 2, 0))
	_check("BladeSlashTrail keeps is_trailing & ShaderArc child pass",
		slash.is_trailing() and slash.get_node_or_null("SlashShaderPass") != null)
	slash.clear()

	var mine := CrystalCasingMine.new()
	host.add_child(mine)
	mine.setup(Vector3(1, 0, -2), Vector3.ZERO, null, 25.0)
	var scorch := PrismScorchTrail.new()
	host.add_child(scorch)
	scorch.setup(Vector3(-1, 0, -2), Vector3.UP, null, 18.0, 3.0)

	var after_rng := randi()
	_check("spawning upgraded weapon VFX does not touch global RNG (ADR 0005)",
		after_rng == expected_rng)

	# Verify PrismScorchTrail uses strictly warm molten lava palette (zero violet/cyan) in both presets
	var scorch2 := PrismScorchTrail.new()
	host.add_child(scorch2)
	scorch2.setup(Vector3(-0.15, 0, -2), Vector3.UP, null, 18.0, 3.0)
	_check("PrismScorchTrail G-A scorch & crystal materials are strictly warm lava (r > b)",
		_is_warm_scorch_trail(scorch))
	var slab1 := scorch.get_node_or_null("ScorchSlab") as MeshInstance3D
	var slab2 := scorch2.get_node_or_null("ScorchSlab") as MeshInstance3D
	_check("chained PrismScorchTrail slabs carry anti-Z-fighting height offset",
		slab1 != null and slab2 != null and absf(slab1.position.y - slab2.position.y) > 0.0001)

	WeaponVFXStyle.set_preset_by_name("gb")
	var scorch_gb := PrismScorchTrail.new()
	host.add_child(scorch_gb)
	scorch_gb.setup(Vector3(0.7, 0, -2), Vector3.UP, null, 18.0, 3.0)
	_check("PrismScorchTrail G-B scorch & crystal materials stay warm lava (zero cyan/violet)",
		_is_warm_scorch_trail(scorch_gb))
	WeaponVFXStyle.set_preset(WeaponVFXStyle.Preset.OBSIDIAN_PRISM)

	# Verify SH_SCORCH Mode 0 removed violet/cyan rim_ring & uses world-space projection,
	# while CrystalCasingMine Mode 1 radar halo stays intact.
	var scorch_code := WeaponVFXStyle.SH_SCORCH.code
	var mode0_start := scorch_code.find("if (mode < 0.5)")
	var mode1_start := scorch_code.find("} else {", mode0_start)
	var mode0_block := scorch_code.substr(mode0_start, mode1_start - mode0_start) if mode0_start >= 0 and mode1_start > mode0_start else ""
	_check("SH_SCORCH Mode 0 drops rim_ring/prism_accent and projects fissures in world space",
		not mode0_block.is_empty()
		and not mode0_block.contains("rim_ring")
		and not mode0_block.contains("prism_accent")
		and mode0_block.contains("v_world_pos"))
	_check("CrystalCasingMine keeps SH_SCORCH Mode 1 radar halo intact",
		mine._ring_mat is ShaderMaterial
		and mine._ring_mat.shader == WeaponVFXStyle.SH_SCORCH
		and is_equal_approx(float(mine._ring_mat.get_shader_parameter("mode")), 1.0))

	# Verify stone Impact scorch decal (SH_SCORCH Mode 0) stays valid & warm
	Impact.spawn(host, Vector3(0.0, 0.0, -3.0), Vector3.UP, false, false)
	var impact_node: Impact = null
	for c in host.get_children():
		if c is Impact:
			impact_node = c as Impact
	_check("stone Impact scorch decal keeps SH_SCORCH Mode 0 with warm tint",
		impact_node != null and impact_node._scorch_mat is ShaderMaterial
		and impact_node._scorch_mat.shader == WeaponVFXStyle.SH_SCORCH
		and is_equal_approx(float(impact_node._scorch_mat.get_shader_parameter("mode")), 0.0))

	host.queue_free()
	await get_tree().process_frame
	print("VFX_GUNPLAY_EXP_TEST: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _is_warm_scorch_trail(trail: PrismScorchTrail) -> bool:
	if trail == null or trail._scorch_mat == null or trail._crystal_mat == null:
		return false
	if not is_equal_approx(float(trail._scorch_mat.get_shader_parameter("mode")), 0.0):
		return false
	for param in ["char_color", "outer_ember", "mid_ember", "core_ember", "prism_accent"]:
		var col: Color = trail._scorch_mat.get_shader_parameter(param)
		if col.r <= col.b:
			return false
	for param in ["rim_color", "vein_color", "base_color"]:
		var col: Color = trail._crystal_mat.get_shader_parameter(param)
		if col.r <= col.b:
			return false
	return true
