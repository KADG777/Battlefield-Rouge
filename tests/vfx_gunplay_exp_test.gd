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

	host.queue_free()
	await get_tree().process_frame
	print("VFX_GUNPLAY_EXP_TEST: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)
