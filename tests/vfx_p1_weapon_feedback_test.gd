extends Node
## Phase P1 (PR-2) headless contract & visual-wiring test suite:
##   1) 5 weapon views + MuzzleFlashRig: 2-frame sharp muzzle flash, thermal ramp,
##      soot smoke (<= 0.48 opacity, 0.18-0.28s), expanded OmniLight3D (range 4.5-5.5m,
##      energy 7.5-10.5, shadow_enabled=false, 0.075s exponential decay, zero leaks)
##   2) Anti-fluorescent laser beam: vfx_weapon_beam + dark refraction sheath,
##      soft_distance >= 0.25, narrowed core, thermal shift ramp, hit sparks & reused
##      short-range OmniLight3D (range ~3.8m, shadow_enabled=false, zero leaks)
##   3) 4-layer Impact + DebrisBurst + blackened soot-charcoal depth-clipped scorch
##      (Mode 0 warm PR #460 safe, Mode 1 mine radar intact) + CrystalImpact noise-etched
##      dissolve & late-life powder sparks (8 PrismMesh direct children preserved)
##   4) ADR 0005 determinism: zero global RNG consumption across all P1 VFX spawns.

var _checks := 0
var _fails := 0


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if ok:
		print("  [ok] %s" % label)
	else:
		_fails += 1
		printerr("  [FAIL] %s" % label)


func _read_text(res_path: String) -> String:
	var f := FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return ""
	return f.get_as_text()


func _ready() -> void:
	await _verify_muzzle_lights_and_rig()
	await _verify_laser_beam_and_hit_light()
	await _verify_4layer_impact_scorch_and_crystal()
	await _verify_adr0005_zero_global_rng()

	if _fails == 0:
		print("ALL PASSED (vfx_p1_weapon_feedback_test: %d checks)" % _checks)
		get_tree().quit(0)
	else:
		printerr("FAIL (%d/%d failed in vfx_p1_weapon_feedback_test)" % [_fails, _checks])
		get_tree().quit(1)


func _verify_adr0005_zero_global_rng() -> void:
	var host := Node3D.new()
	add_child(host)
	var cam := Camera3D.new()
	host.add_child(cam)
	var weapon := Weapon.new()
	weapon.data = load("res://weapons/laser/laser.tres") as WeaponData
	weapon.camera = cam
	host.add_child(weapon)
	var rig := MuzzleFlashRig.new()
	host.add_child(rig)
	await get_tree().process_frame

	seed(0x9191)
	var expected_rng := randi()

	seed(0x9191)
	rig.trigger_shot("shotgun", 0.72)
	rig._process(0.016)
	_check("ADR 0005: MuzzleFlashRig consumes zero global RNG", randi() == expected_rng)

	seed(0x9191)
	weapon._beam_origin = Vector3(0.0, 1.2, 0.0)
	weapon._beam_end = Vector3(0.0, 1.2, -5.0)
	weapon._beam_hit_normal = Vector3.BACK
	weapon._beam_hitting = true
	weapon.beam_heat = 0.75
	weapon._beam_spark_phase = 0.12
	weapon._update_beam_visual()
	weapon._stop_beam()
	_check("ADR 0005: Weapon laser beam visual consumes zero global RNG", randi() == expected_rng)

	seed(0x9191)
	DebrisBurst.spawn(host, Vector3(0.0, 1.0, -3.0), Vector3.BACK, false)
	_check("ADR 0005: DebrisBurst consumes zero global RNG", randi() == expected_rng)

	seed(0x9191)
	var probe_gpu := GPUParticles3D.new()
	probe_gpu.queue_free()
	var after_gpu_ctor := randi()
	seed(0x9191)
	Impact.spawn(host, Vector3(0.0, 1.0, -3.0), Vector3.BACK, false, true)
	var impact_rng := randi()
	_check("ADR 0005: Impact + DebrisBurst consumes zero extra global RNG beyond engine GPUParticles3D ctor",
		impact_rng == after_gpu_ctor)

	seed(0x9191)
	CrystalImpact.spawn(host, Vector3(-0.6, 1.1, -2.5), Vector3.BACK, true)
	_check("ADR 0005: CrystalImpact consumes zero global RNG", randi() == expected_rng)

	host.queue_free()
	await get_tree().process_frame


func _verify_muzzle_lights_and_rig() -> void:
	# 1a. Exponential decay envelope contract (2-frame peak hold + 0.075s exponential tail)
	var e0 := CrystalReassemblyUtil.muzzle_light_envelope(0.0)
	var e1 := CrystalReassemblyUtil.muzzle_light_envelope(0.016)
	var e2 := CrystalReassemblyUtil.muzzle_light_envelope(0.033)
	var e_mid := CrystalReassemblyUtil.muzzle_light_envelope(0.033 + 0.0375)
	var e_end := CrystalReassemblyUtil.muzzle_light_envelope(CrystalReassemblyUtil.MUZZLE_LIGHT_TOTAL_TIME + 0.001)
	_check("Muzzle light envelope peaks at 1.0, holds high for 2 frames, decays exponentially in 0.075s to 0",
		is_equal_approx(e0, 1.0)
		and e1 >= 0.90
		and e2 >= 0.84
		and e_mid > 0.02 and e_mid < 0.25
		and is_equal_approx(e_end, 0.0))

	# 1b. All 5 primary weapon views
	var views := [
		["obsidian_pistol", "res://weapons/obsidian_pistol/obsidian_pistol_view.tscn"],
		["rifle", "res://weapons/rifle/rifle_view.tscn"],
		["shotgun", "res://weapons/shotgun/shotgun_view.tscn"],
		["gatling", "res://weapons/gatling/gatling_view.tscn"],
		["laser", "res://weapons/laser/laser_view.tscn"],
	]
	var host := Node3D.new()
	add_child(host)
	for entry in views:
		var wid: String = entry[0]
		var scene_path: String = entry[1]
		var packed := load(scene_path) as PackedScene
		var view := packed.instantiate() as Node3D
		host.add_child(view)
		await get_tree().process_frame

		var muzzle := view.get_node_or_null("Muzzle") as Node3D
		var mlight := muzzle.get_node_or_null("MuzzleLight") as OmniLight3D if muzzle != null else null
		_check("%s view has reused Muzzle/MuzzleLight (range in [4.5,5.5], shadow=false)" % wid,
			mlight != null
			and mlight.omni_range >= 4.5 - 0.001 and mlight.omni_range <= 5.5 + 0.001
			and not mlight.shadow_enabled)
		if mlight != null:
			var lights_before := muzzle.find_children("*", "OmniLight3D", true, false).size()
			view.call("kick_fire")
			var peak_e := mlight.light_energy
			_check("%s kick_fire peaks in [7.5, 10.5] and becomes visible (e=%.2f)" % [wid, peak_e],
				peak_e >= 7.5 - 0.001 and peak_e <= 10.5 + 0.001 and mlight.visible)
			view.call("_process", 0.016)
			var f1_e := mlight.light_energy
			view.call("_process", 0.055)
			var tail_e := mlight.light_energy
			view.call("_process", 0.060)
			var end_e := mlight.light_energy
			var end_vis := mlight.visible
			view.call("kick_fire")
			var lights_after := muzzle.find_children("*", "OmniLight3D", true, false).size()
			_check("%s muzzle light holds 2f, decays exponentially to 0, reuses node (0 leak)" % wid,
				f1_e >= peak_e * 0.85
				and tail_e > 0.0 and tail_e < peak_e * 0.35
				and is_equal_approx(end_e, 0.0) and not end_vis
				and lights_after == lights_before)
		view.queue_free()
		await get_tree().process_frame

	# 1c. MuzzleFlashRig standalone & under weapon view
	var rig := MuzzleFlashRig.new()
	host.add_child(rig)
	await get_tree().process_frame
	rig.configure("shotgun")
	rig.trigger_shot("shotgun", 0.7)
	var rig_light := rig.get_node_or_null("RigMuzzleLight") as OmniLight3D
	var smoke_card := rig.get_node_or_null("GunsmokeWisp") as MeshInstance3D
	var smoke_mat := smoke_card.material_override as ShaderMaterial if smoke_card != null else null
	var smoke_op := float(smoke_mat.get_shader_parameter("opacity")) if smoke_mat != null else 1.0
	_check("MuzzleFlashRig enforces 2-frame flash, soot smoke (<=0.48), and expanded RigMuzzleLight",
		MuzzleFlashRig.FLASH_TIME <= 0.035
		and smoke_mat != null and smoke_mat.shader == WeaponVFXStyle.SH_SOOT_SMOKE
		and smoke_op > 0.0 and smoke_op <= 0.48
		and rig_light != null and not rig_light.shadow_enabled
		and rig_light.omni_range >= 4.5 and rig_light.omni_range <= 5.5
		and rig_light.light_energy >= 7.5 and rig_light.light_energy <= 10.5)
	rig._process(0.036)
	var flash_off_after_2f := not rig._star_root.visible
	var smoke_still_on := smoke_card.visible
	rig._process(0.28)
	_check("MuzzleFlashRig flash ends after 2 frames while soot wisp dissolves and light zeros",
		flash_off_after_2f and smoke_still_on
		and not smoke_card.visible
		and is_equal_approx(rig_light.light_energy, 0.0) and not rig_light.visible)

	# When parent already owns MuzzleLight, RigMuzzleLight stays muted (zero double lights)
	var muzzle_holder := Node3D.new()
	host.add_child(muzzle_holder)
	var ext_light := OmniLight3D.new()
	ext_light.name = "MuzzleLight"
	muzzle_holder.add_child(ext_light)
	var rig2 := MuzzleFlashRig.new()
	muzzle_holder.add_child(rig2)
	await get_tree().process_frame
	rig2.trigger_shot("rifle", 0.0)
	var rig2_light := rig2.get_node_or_null("RigMuzzleLight") as OmniLight3D
	_check("MuzzleFlashRig mutes RigMuzzleLight when parent Muzzle already owns MuzzleLight",
		rig2_light != null and is_equal_approx(rig2_light.light_energy, 0.0) and not rig2_light.visible)

	# 1d. Shader contracts for muzzle & ballistic thermal shift ramp
	for spath in [
		"res://assets/shaders/vfx_weapon_muzzle.gdshader",
		"res://assets/shaders/vfx_weapon_ballistic.gdshader",
	]:
		var sh := load(spath) as Shader
		var src := _read_text(spath)
		_check("%s loads cleanly with vfx_thermal_shift_ramp and clean blend_add ALBEDO" % spath.get_file(),
			sh != null and src.contains("vfx_thermal_shift_ramp")
			and src.contains("ALBEDO = rgb * COLOR.rgb;"))

	host.queue_free()
	await get_tree().process_frame


func _verify_laser_beam_and_hit_light() -> void:
	var beam_sh := load("res://assets/shaders/vfx_weapon_beam.gdshader") as Shader
	var beam_src := _read_text("res://assets/shaders/vfx_weapon_beam.gdshader")
	var sheath_sh := load("res://assets/shaders/vfx_weapon_beam_sheath.gdshader") as Shader
	var sheath_src := _read_text("res://assets/shaders/vfx_weapon_beam_sheath.gdshader")
	_check("vfx_weapon_beam.gdshader compiles with thermal ramp, depth soft >=0.25, and helical erosion",
		beam_sh != null
		and beam_src.contains("vfx_thermal_shift_ramp")
		and beam_src.contains("vfx_depth_soft")
		and beam_src.contains("erode_cut")
		and beam_src.contains("ALBEDO = rgb * COLOR.rgb;"))
	_check("vfx_weapon_beam_sheath.gdshader compiles with dark absorption, refraction, and depth soft",
		sheath_sh != null
		and sheath_src.contains("blend_mix")
		and sheath_src.contains("screen_tex")
		and sheath_src.contains("vfx_depth_soft"))

	var beam_mat := WeaponVFXStyle.make_beam_material(1.0)
	_check("WeaponVFXStyle.make_beam_material sets soft_distance >= 0.25",
		float(beam_mat.get_shader_parameter("soft_distance")) >= 0.25 - 0.001)

	# Instantiate real Weapon with laser data and exercise _update_beam_visual / _stop_beam
	var host := Node3D.new()
	add_child(host)
	var cam := Camera3D.new()
	host.add_child(cam)
	var weapon := Weapon.new()
	weapon.data = load("res://weapons/laser/laser.tres") as WeaponData
	weapon.camera = cam
	host.add_child(weapon)
	await get_tree().process_frame

	weapon._beam_origin = Vector3(0.0, 1.2, 0.0)
	weapon._beam_end = Vector3(0.0, 1.2, -5.0)
	weapon._beam_hit_normal = Vector3.BACK
	weapon._beam_hitting = true
	weapon.beam_heat = 0.65
	weapon._beam_spark_phase = 0.15
	weapon._update_beam_visual()

	var bv := weapon.get_beam_visual()
	var core_mi := bv.get_node_or_null("InnerCore") as MeshInstance3D if bv != null else null
	var sheath_mi := bv.get_node_or_null("DarkSheath") as MeshInstance3D if bv != null else null
	var hit_light := bv.get_node_or_null("HitLight") as OmniLight3D if bv != null else null
	var hit_sparks := bv.get_node_or_null("HitSparks") as Node3D if bv != null else null
	var children_first := bv.get_child_count() if bv != null else 0
	var core_r := core_mi.transform.basis.x.length() if core_mi != null else 1.0
	_check("Weapon BeamVisual narrows core (~25%), adds DarkSheath, HitSparks & 3.8m unshadowed HitLight",
		bv != null and bv.visible
		and core_r <= 0.0175
		and sheath_mi != null and sheath_mi.material_override is ShaderMaterial
		and (sheath_mi.material_override as ShaderMaterial).shader == WeaponVFXStyle.SH_BEAM_SHEATH
		and hit_sparks != null and hit_sparks.visible and hit_sparks.get_child_count() == Weapon.BEAM_HIT_SPARK_COUNT
		and hit_light != null and hit_light.visible and not hit_light.shadow_enabled
		and is_equal_approx(hit_light.omni_range, 3.8) and hit_light.light_energy >= 5.0)

	# Repeated updates must reuse all nodes (zero node leaks)
	for step in 5:
		weapon._beam_spark_phase += 0.016
		weapon._update_beam_visual()
	var children_after := bv.get_child_count()
	# Miss & stop must cleanly zero HitLight and hide HitSparks
	weapon._beam_hitting = false
	weapon._update_beam_visual()
	var off_on_miss := is_equal_approx(hit_light.light_energy, 0.0) and not hit_light.visible and not hit_sparks.visible
	weapon._beam_hitting = true
	weapon._update_beam_visual()
	weapon._stop_beam()
	var off_on_stop := is_equal_approx(hit_light.light_energy, 0.0) and not hit_light.visible and not bv.visible
	_check("Weapon laser HitLight & HitSparks reuse nodes (0 leak) and zero cleanly on miss/stop",
		children_after == children_first and off_on_miss and off_on_stop)

	host.queue_free()
	await get_tree().process_frame


func _verify_4layer_impact_scorch_and_crystal() -> void:
	var host := Node3D.new()
	add_child(host)

	# 3a. 4-layer Impact + rate-limited/pooled OmniLight3D
	Impact.spawn(host, Vector3(0.0, 1.0, -3.0), Vector3.BACK, false, true)
	var imp: Impact = null
	for c in host.get_children():
		if c is Impact:
			imp = c as Impact
	var soot_node := imp.get_node_or_null("ImpactSootPuff") as MeshInstance3D if imp != null else null
	var soot_mat := soot_node.material_override as ShaderMaterial if soot_node != null else null
	var soot_op := float(soot_mat.get_shader_parameter("opacity")) if soot_mat != null else 1.0
	var spark_mesh := imp.draw_pass_1 as CylinderMesh if imp != null else null
	var spark_mat := spark_mesh.material as ShaderMaterial if spark_mesh != null else null
	var pmat := imp.process_material as ParticleProcessMaterial if imp != null else null
	_check("Impact provides 4 layers (2f star flash, soot <=0.48, aligned thermal sparks, Mode 0 scorch)",
		imp != null
		and imp._flash_node != null and imp._flash_life <= 0.05
		and soot_mat != null and soot_mat.shader == WeaponVFXStyle.SH_SOOT_SMOKE and soot_op <= 0.48
		and pmat != null and pmat.particle_flag_align_y
		and spark_mat != null and spark_mat.shader == WeaponVFXStyle.SH_BALLISTIC
		and imp._scorch_mat != null and imp._scorch_mat.shader == WeaponVFXStyle.SH_SCORCH
		and is_equal_approx(float(imp._scorch_mat.get_shader_parameter("mode")), 0.0))

	# Stress-spawn 9 more impacts to verify rate-limited unshadowed transient lights cap at MAX_IMPACT_LIGHTS (4)
	# without injecting extra sibling nodes under host (preserves gun_feel_test node-count contract)
	for k in 9:
		Impact.spawn(host, Vector3(float(k) * 0.4, 1.0, -3.0), Vector3.BACK, false, false)
	var all_lights := host.find_children("*", "OmniLight3D", true, false)
	var all_unshadowed := true
	for l in all_lights:
		if (l as OmniLight3D).shadow_enabled:
			all_unshadowed = false
	_check("Impact transient OmniLight3D caps at <= %d unshadowed lights with zero sibling pool node" % Impact.MAX_IMPACT_LIGHTS,
		host.get_node_or_null("__ImpactLightPool") == null
		and all_lights.size() > 0 and all_lights.size() <= Impact.MAX_IMPACT_LIGHTS and all_unshadowed)
	for c in host.get_children():
		if c is Impact:
			(c as Impact)._process(Impact.IMPACT_LIGHT_TIME + 0.02)
	_check("Impact transient lights release slots and zero out cleanly after lifetime",
		Impact._active_lights == 0 and all_lights.all(func(l): return not (l as OmniLight3D).visible and is_equal_approx((l as OmniLight3D).light_energy, 0.0)))

	# 3b. Scorch shader Mode 0 (warm char + depth clip + thermal cooling, zero violet) & Mode 1 intact
	var scorch_src := _read_text("res://assets/shaders/vfx_weapon_scorch.gdshader")
	var m0_start := scorch_src.find("if (mode < 0.5)")
	var m1_start := scorch_src.find("} else {", m0_start)
	var m0_block := scorch_src.substr(m0_start, m1_start - m0_start) if m0_start >= 0 and m1_start > m0_start else ""
	var m1_block := scorch_src.substr(m1_start) if m1_start >= 0 else ""
	_check("vfx_weapon_scorch Mode 0 uses thermal ramp, depth clip & soot anchor without prism_accent/rim_ring",
		m0_block.contains("vfx_thermal_shift_ramp")
		and m0_block.contains("vfx_depth_delta")
		and m0_block.contains("v_world_pos")
		and not m0_block.contains("rim_ring")
		and not m0_block.contains("prism_accent"))
	_check("vfx_weapon_scorch Mode 1 mine radar halo preserved intact",
		m1_block.contains("sonar_ring") and m1_block.contains("outer_ring") and m1_block.contains("prism_accent"))

	# 3c. CrystalImpact noise-etched dissolve + late-life powder sparks + no harsh solid white ring
	var shard_src := _read_text("res://assets/shaders/vfx_weapon_crystal_shard.gdshader")
	_check("vfx_weapon_crystal_shard.gdshader implements procedural noise dissolve & thermal burn edge",
		shard_src.contains("uniform float dissolve")
		and shard_src.contains("discard;")
		and shard_src.contains("vfx_thermal_shift_ramp"))

	var ci := CrystalImpact.spawn(host, Vector3(-1.0, 1.2, -2.0), Vector3.BACK, true) as CrystalImpact
	var direct_ok := ci != null and ci.get_child_count() == CrystalImpact.SHARDS
	if direct_ok:
		for ch in ci.get_children():
			if not (ch is MeshInstance3D and (ch as MeshInstance3D).mesh is PrismMesh):
				direct_ok = false
				break
	_check("CrystalImpact keeps exactly 8 direct PrismMesh shard children", direct_ok)

	# Advance CrystalImpact to 75% lifetime: shards dissolve via shader instead of shrinking to zero
	ci._process(CrystalImpact.LIFETIME * 0.75)
	var dis_val := float(ci._dark_shard_mat.get_shader_parameter("dissolve"))
	var shard_scale := (ci.get_child(0) as MeshInstance3D).scale.x
	_check("CrystalImpact shards etch-dissolve in late life rather than shrinking to zero (dis=%.2f, s=%.2f)" % [dis_val, shard_scale],
		dis_val > 0.45 and shard_scale > 0.65 * ci.scale_used)

	# Inspect sibling _CrystalBurstOverlay for compact 2f star, thin eroded ring, soot wisp & dust sparks
	var overlay: Node3D = null
	for c in host.get_children():
		if c is Node3D and c.get_node_or_null("CrystalFractureRing") != null:
			overlay = c as Node3D
	var ring_mi := overlay.get_node_or_null("CrystalFractureRing") as MeshInstance3D if overlay != null else null
	var ring_thick := float((ring_mi.material_override as ShaderMaterial).get_shader_parameter("ring_thickness")) if ring_mi != null else 1.0
	var ash_mi := overlay.get_node_or_null("CrystalAshWisp") as MeshInstance3D if overlay != null else null
	var dust0 := overlay.get_node_or_null("CrystalDustSpark_0") as MeshInstance3D if overlay != null else null
	var dust_hidden_early := dust0 != null and not dust0.visible
	if overlay != null:
		overlay._process(0.24)
	var dust_visible_late := dust0 != null and dust0.visible
	_check("CrystalImpact overlay drops thick solid white circle and spawns late-life crystal powder sparks",
		overlay != null
		and ring_thick <= 0.08
		and ash_mi != null
		and dust_hidden_early and dust_visible_late)

	host.queue_free()
	await get_tree().process_frame
