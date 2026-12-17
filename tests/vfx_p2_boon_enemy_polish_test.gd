extends Node
## Phase P2 (PR-3 Final Package) headless contract & audit test suite:
##   1) 3A SlothStasis transparent hex crystal shield (zero bg * fill, alpha <= 0.04 interior,
##      vfx_intersection_rim contact seam, single-DrawCall MultiMesh gold dust in SlothAmberField)
##   2) DOOM Eternal 3-Layer VolumetricBlast (ignition core + child-owned shadowless capped
##      OmniLight3D releasing to 0 + 2-5 vfx_soot_smoke cards <= 0.48 opacity + fractured char core
##      + velocity-stretched sparks + depth-softened ground shock ring)
##   3) Hades II dark obsidian-ink SorrowPool/Crest/Ripple & DualVortex with vfx_depth_soft
##   4) BoonVfxParticles upgraded to single-DrawCall MultiMesh + vfx_boon_particle.gdshader
##   5) Enemy VFX: 70% studio glint reduction, dynamic CLEARCOAT [0.25..0.65], 3-plane star
##      crossed_trail_mesh + grazing fade, shockwave depth rim (wave_mode==5 preserved),
##      shatter noise-etch dissolve + child-owned capped shadowless death flash light
##   6) Repo-wide combat path zero rendered bare SHADING_MODE_UNSHADED audit
##   7) ADR 0005 determinism: zero global RNG consumption across P2 VFX spawns.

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
	await _verify_sloth_stasis_3a()
	await _verify_volumetric_blast_3layer()
	await _verify_sorrow_and_dual_vortex_ink()
	await _verify_boon_particles_shader_multimesh()
	await _verify_enemy_vfx_upgrades()
	await _verify_combat_unshaded_zero_audit()
	await _verify_adr0005_zero_global_rng()

	if _fails == 0:
		print("ALL PASSED (vfx_p2_boon_enemy_polish_test: %d checks)" % _checks)
		get_tree().quit(0)
	else:
		printerr("FAIL (%d/%d failed in vfx_p2_boon_enemy_polish_test)" % [_fails, _checks])
		get_tree().quit(1)


func _verify_sloth_stasis_3a() -> void:
	var sh := load("res://assets/shaders/vfx_boon_sloth_stasis.gdshader") as Shader
	_check("vfx_boon_sloth_stasis.gdshader loads & compiles", sh != null)
	var src := _read_text("res://assets/shaders/vfx_boon_sloth_stasis.gdshader")
	_check("SlothStasis removes solid bg * interior washout", not src.contains("bg *") and not src.contains("hint_screen_texture"))
	_check("SlothStasis wires Reverse-Z depth_tex + vfx_intersection_rim + vfx_hex_grid",
		src.contains("hint_depth_texture")
		and src.contains("vfx_intersection_rim(")
		and src.contains("vfx_depth_soft(")
		and src.contains("vfx_hex_grid("))
	_check("SlothStasis dome interior veil strictly <= 0.04",
		src.contains("interior_veil = 0.018"))
	var sloth_src := _read_text("res://buffs/effects/sloth_effect.gd")
	_check("SlothAmberField mounts low-DrawCall MultiMesh gold dust motes",
		sloth_src.contains("SlothStasisGoldDust")
		and sloth_src.contains("MultiMeshInstance3D")
		and sloth_src.contains("SHADER_PARTICLE"))


func _verify_volumetric_blast_3layer() -> void:
	var sh := load("res://assets/shaders/vfx_boon_volumetric_blast.gdshader") as Shader
	_check("vfx_boon_volumetric_blast.gdshader loads & compiles", sh != null)
	var src := _read_text("res://assets/shaders/vfx_boon_volumetric_blast.gdshader")
	_check("VolumetricBlast shader removes translucent bg * bubble & uses thermal ramp + depth_soft",
		not src.contains("bg *")
		and src.contains("vfx_thermal_shift_ramp(")
		and src.contains("vfx_depth_soft("))

	var stage := Node3D.new()
	add_child(stage)
	await get_tree().process_frame

	var parent_lights_before := 0
	for c in stage.get_children():
		if c is OmniLight3D:
			parent_lights_before += 1

	var burst := BoonVfxStyle.spawn_volumetric_burst(
		stage, Vector3(0.5, 1.1, -1.2), Color(0.98, 0.34, 0.14), 1.65, 0.36, true
	)
	_check("spawn_volumetric_burst returns valid root node", burst != null)

	var parent_lights_after := 0
	for c in stage.get_children():
		if c is OmniLight3D:
			parent_lights_after += 1
	_check("VolumetricBlast never injects sibling OmniLight3D into parent",
		parent_lights_after == parent_lights_before)

	var flash_core := burst.get_node_or_null("BlastIgnitionCore") as MeshInstance3D
	var char_core := burst.get_node_or_null("BlastCharCore") as MeshInstance3D
	var light := burst.get_node_or_null("BlastTransientLight") as OmniLight3D
	var shock_ring := burst.get_node_or_null("BlastGroundShockRing") as MeshInstance3D
	_check("VolumetricBlast Layer 1: white-hot ignition core + child shadowless OmniLight3D",
		flash_core != null
		and light != null
		and not light.shadow_enabled
		and light.light_energy >= 6.0
		and light.omni_range >= 5.0)

	var soot_count := 0
	var soot_ok := true
	for c in burst.get_children():
		if c is MeshInstance3D and c.name.begins_with("BlastSootSmoke"):
			soot_count += 1
			var smat := (c as MeshInstance3D).material_override as ShaderMaterial
			if smat == null or smat.shader == null or not smat.shader.resource_path.ends_with("vfx_soot_smoke.gdshader"):
				soot_ok = false
			elif float(smat.get_shader_parameter("opacity")) > 0.48 + 0.001:
				soot_ok = false
	_check("VolumetricBlast Layer 2: 2-5 vfx_soot_smoke cards (<= 0.48 opacity) + fractured char core",
		soot_count >= 2 and soot_count <= 5 and soot_ok
		and char_core != null and char_core.material_override is ShaderMaterial)

	var found_particles := false
	for c in stage.get_children():
		if c is BoonVfxParticles:
			found_particles = true
	_check("VolumetricBlast Layer 3: velocity-stretched sparks + depth-softened ground shock ring",
		found_particles and shock_ring != null and shock_ring.material_override is ShaderMaterial)

	# Concurrency cap & leak-free release check
	var extras: Array[Node3D] = [burst]
	for i in 7:
		extras.append(BoonVfxStyle.spawn_volumetric_burst(
			stage, Vector3(float(i), 1.0, -2.0), Color(1.0, 0.3, 0.1), 1.4, 0.30, false
		))
	_check("VolumetricBlast transient lights respect concurrency cap <= MAX_BLAST_LIGHTS",
		BoonVfxStyle.active_blast_light_count() <= BoonVfxStyle.MAX_BLAST_LIGHTS
		and BoonVfxStyle.active_blast_light_count() > 0)

	for b in extras:
		if is_instance_valid(b):
			b.queue_free()
	stage.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("VolumetricBlast light slots release cleanly to 0 on tree exit",
		BoonVfxStyle.active_blast_light_count() == 0)


func _verify_sorrow_and_dual_vortex_ink() -> void:
	var shaders: Array[String] = [
		"res://assets/shaders/vfx_boon_sorrow_pool.gdshader",
		"res://assets/shaders/vfx_boon_sorrow_crest.gdshader",
		"res://assets/shaders/vfx_boon_sorrow_ripple.gdshader",
		"res://assets/shaders/vfx_boon_dual_vortex.gdshader",
	]
	for path: String in shaders:
		var sh := load(path) as Shader
		var src := _read_text(path)
		var short: String = path.get_file()
		_check("%s loads & wires depth_tex + vfx_depth_soft + vfx_intersection_rim + thermal ramp" % short,
			sh != null
			and src.contains("hint_depth_texture")
			and src.contains("vfx_depth_soft(")
			and src.contains("vfx_intersection_rim(")
			and src.contains("vfx_thermal_shift_ramp("))
		_check("%s anchors with Hades II dark obsidian ink base" % short,
			src.contains("ink_base") or src.contains("ink_trough") or src.contains("ink_core") or src.contains("ink_anchor"))


func _verify_boon_particles_shader_multimesh() -> void:
	var psh := load("res://assets/shaders/vfx_boon_particle.gdshader") as Shader
	var psrc := _read_text("res://assets/shaders/vfx_boon_particle.gdshader")
	_check("vfx_boon_particle.gdshader loads with INSTANCE_CUSTOM velocity stretch + thermal ramp + noise etch",
		psh != null
		and psrc.contains("INSTANCE_CUSTOM")
		and psrc.contains("vfx_thermal_shift_ramp(")
		and psrc.contains("vfx_depth_soft(")
		and psrc.contains("discard"))

	var host := Node3D.new()
	add_child(host)
	await get_tree().process_frame
	var burst := BoonVfxParticles.spawn_burst(
		host, Vector3.ZERO, 16, 0.5,
		2.0, 5.0, 1.5, 3.5, 9.5, 0.08,
		Color(1.0, 0.85, 0.4), Color(1.0, 0.35, 0.1), 2.4, 7.0, 0.2, 0.0, 2.0
	)
	var mmi: MultiMeshInstance3D = null
	for c in burst.get_children():
		if c is MultiMeshInstance3D:
			mmi = c as MultiMeshInstance3D
	var mat := mmi.material_override as ShaderMaterial if mmi != null else null
	_check("BoonVfxParticles uses single-DrawCall MultiMesh (use_custom_data) + ShaderMaterial (zero UNSHADED)",
		mmi != null
		and mmi.multimesh != null
		and mmi.multimesh.use_custom_data
		and mmi.multimesh.instance_count == 16
		and mat != null
		and mat.shader != null
		and mat.shader.resource_path.ends_with("vfx_boon_particle.gdshader"))
	host.queue_free()
	await get_tree().process_frame


func _verify_enemy_vfx_upgrades() -> void:
	var common_src := _read_text("res://assets/shaders/vfx_enemy_common.gdshaderinc")
	_check("vfx_enemy_common reduces hardcoded vfx_studio_glint by 70% (scale 0.30)",
		common_src.contains("VFX_STUDIO_GLINT_SCALE = 0.30"))

	var proj_sh := load("res://assets/shaders/vfx_enemy_projectile.gdshader") as Shader
	var proj_src := _read_text("res://assets/shaders/vfx_enemy_projectile.gdshader")
	_check("vfx_enemy_projectile eliminates fixed CLEARCOAT = 1.0 and modulates in [0.25, 0.65]",
		proj_sh != null
		and not proj_src.contains("CLEARCOAT = 1.0")
		and proj_src.contains("mix(0.25, 0.65"))

	var status_sh := load("res://assets/shaders/vfx_enemy_status.gdshader") as Shader
	var status_src := _read_text("res://assets/shaders/vfx_enemy_status.gdshader")
	_check("vfx_enemy_status eliminates fixed CLEARCOAT = 1.0",
		status_sh != null and not status_src.contains("CLEARCOAT = 1.0"))

	# 3-plane star cross-section trail mesh: 3 planes * 6 segs * 6 verts = 108 verts
	var trail_mesh := EnemyVfxStyle.crossed_trail_mesh(0.28, 1.2)
	var arr := trail_mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	_check("EnemyVfxStyle.crossed_trail_mesh upgrades to 3-plane star cross-section (108 verts)",
		verts.size() == 108)

	var trail_sh := load("res://assets/shaders/vfx_enemy_trail.gdshader") as Shader
	var trail_src := _read_text("res://assets/shaders/vfx_enemy_trail.gdshader")
	_check("vfx_enemy_trail wires grazing abs(dot(N, V)) fade + noise edge tear + depth_soft",
		trail_sh != null
		and trail_src.contains("abs(dot(normalize(NORMAL), normalize(VIEW)))")
		and trail_src.contains("grazing_fade")
		and trail_src.contains("vfx_depth_soft("))

	var wave_sh := load("res://assets/shaders/vfx_enemy_shockwave.gdshader") as Shader
	var wave_src := _read_text("res://assets/shaders/vfx_enemy_shockwave.gdshader")
	_check("vfx_enemy_shockwave wires Reverse-Z depth_soft + intersection_rim & preserves wave_mode==5",
		wave_sh != null
		and wave_src.contains("hint_depth_texture")
		and wave_src.contains("vfx_depth_soft(")
		and wave_src.contains("vfx_intersection_rim(")
		and wave_src.contains("wave_mode == 5")
		and not wave_src.contains("CLEARCOAT = 1.0"))

	var shat_sh := load("res://assets/shaders/vfx_enemy_shatter.gdshader") as Shader
	var shat_src := _read_text("res://assets/shaders/vfx_enemy_shatter.gdshader")
	_check("vfx_enemy_shatter eliminates CLEARCOAT=1.0 & adds noise-etched dissolve to Sloth/Wrath",
		shat_sh != null
		and not shat_src.contains("CLEARCOAT = 1.0")
		and shat_src.count("if (dissolve_noise < dissolve_t") >= 3)

	# Death flash light cap & cleanup
	var host := Node3D.new()
	add_child(host)
	await get_tree().process_frame
	var owners: Array[Node3D] = []
	for i in 6:
		var o := Node3D.new()
		host.add_child(o)
		EnemyVfxStyle.attach_death_flash_light(o, Color(1.0, 0.5, 0.2), Vector3.UP, 5.8, 5.4, 0.12)
		owners.append(o)
	var first_light := owners[0].get_node_or_null("EnemyDeathFlashLight") as OmniLight3D
	_check("Enemy death flash light is child-owned, shadowless, and concurrency-capped <= 4",
		first_light != null
		and not first_light.shadow_enabled
		and EnemyVfxStyle.active_death_light_count() <= EnemyVfxStyle.MAX_DEATH_FLASH_LIGHTS
		and EnemyVfxStyle.active_death_light_count() > 0)
	host.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("Enemy death flash light slots release cleanly to 0 on tree exit",
		EnemyVfxStyle.active_death_light_count() == 0)

	# Carbon R1 regressions: valid beam uniforms, uncapped cylinder UVs, shockwave opacity fade,
	# and detached-owner guard on attach_death_flash_light.
	var detached := Node3D.new()
	var detached_light := EnemyVfxStyle.attach_death_flash_light(detached, Color.WHITE)
	_check("attach_death_flash_light refuses detached owner (zero slot leak)",
		detached_light == null and EnemyVfxStyle.active_death_light_count() == 0)
	detached.free()

	var aspect_src := _read_text("res://weapons/aspects/weapon_aspect_vfx.gd")
	_check("PrismRefractorTower split beams use uncapped cylinders + valid vfx_weapon_beam uniforms",
		aspect_src.contains("om.cap_top = false")
		and aspect_src.contains("cm.cap_bottom = false")
		and aspect_src.contains('"cold_outer"')
		and aspect_src.contains('"beam_length"')
		and not aspect_src.contains('"outer_color"'))

	var fear_src := _read_text("res://actors/enemy/fear/fear_realm_enemy.gd")
	_check("Fear Watcher sniper lock line uses uncapped cylinder + vfx_weapon_beam (no trail UV clip)",
		fear_src.contains("_line_mesh.cap_top = false")
		and fear_src.contains("_line_mesh.cap_bottom = false")
		and fear_src.contains("WeaponVFXStyle.make_beam_material(0.0)")
		and fear_src.contains('"beam_length"'))

	var zd_src := _read_text("res://zone/zone_director.gd")
	_check("ZoneDirector shockwave uses radial_wave_band_mesh + opacity fadeout",
		zd_src.contains("EnemyVfxStyle.radial_wave_band_mesh(")
		and zd_src.contains('"opacity"')
		and wave_src.contains("uniform float opacity"))


func _collect_gd_files(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not fname.begins_with("."):
			var full := dir_path.path_join(fname)
			if dir.current_is_dir():
				_collect_gd_files(full, out)
			elif fname.ends_with(".gd"):
				out.append(full)
		fname = dir.get_next()
	dir.list_dir_end()


func _verify_combat_unshaded_zero_audit() -> void:
	var combat_dirs := [
		"res://actors",
		"res://buffs",
		"res://weapons",
		"res://components",
	]
	var extra_combat_files := [
		"res://zone/capture_point.gd",
		"res://zone/zone_director.gd",
		"res://levels/climax/doppelganger_spawn.gd",
	]
	# Explicitly exempted invisible legacy test-contract stubs (not rendered on screen):
	#   - sorrow_cry.gd (ring.transparency = 1.0, asserted by realm_balance_test)
	#   - blade_slash_trail.gd (albedo_color = Color(0,0,0,0), asserted by mind_blade_feel_test)
	var allowed_invisible_stubs := {
		"res://actors/enemy/sorrow/sorrow_cry.gd": "ring.transparency = 1.0",
		"res://weapons/melee/blade_slash_trail.gd": "Color(0.0, 0.0, 0.0, 0.0)",
	}
	var files: Array[String] = []
	for d in combat_dirs:
		_collect_gd_files(d, files)
	for f in extra_combat_files:
		files.append(f)

	var offenders: Array[String] = []
	for path in files:
		var src := _read_text(path)
		if src.contains("SHADING_MODE_UNSHADED"):
			if allowed_invisible_stubs.has(path) and src.contains(String(allowed_invisible_stubs[path])):
				continue
			offenders.append(path)
	_check("Combat VFX paths have zero rendered bare SHADING_MODE_UNSHADED prototypes (offenders=%s)" % [str(offenders)],
		offenders.is_empty())


func _verify_adr0005_zero_global_rng() -> void:
	seed(0x50325646)
	var expected := randf()

	seed(0x50325646)
	var host := Node3D.new()
	add_child(host)
	await get_tree().process_frame

	var b := BoonVfxStyle.spawn_volumetric_burst(
		host, Vector3(1.2, 1.0, -2.0), Color(0.98, 0.34, 0.14), 1.65, 0.30, true
	)
	var _p := BoonVfxParticles.spawn_burst(
		host, Vector3.ZERO, 12, 0.35, 1.5, 4.0, 1.0, 3.0, 9.0, 0.07,
		Color(0.3, 0.8, 1.0), Color(0.1, 0.6, 1.0), 2.0, 5.0
	)
	var _t := EnemyVfxStyle.crossed_trail_mesh(0.24, 1.15)
	var _l := EnemyVfxStyle.attach_death_flash_light(host, Color(1.0, 0.6, 0.2))
	var actual := randf()
	_check("ADR 0005: P2 Boon/Enemy VFX spawns consume zero global gameplay RNG",
		is_equal_approx(actual, expected))

	if is_instance_valid(b):
		b.queue_free()
	host.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
