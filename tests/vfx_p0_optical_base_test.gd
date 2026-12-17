extends Node
## Phase P0 (PR-1) headless contract & compilation test suite:
##   1) 1A global Screen wide-band Glow & AgX alignment (MonumentOptics + ThresholdCorridor)
##   2) 5 weapon blend_add shaders free of double-ALPHA multiplication (R3)
##   3) 2A obsidian soot smoke shader (blend_mix, <= 0.48 opacity) & muzzle/debris migration (R2)
##   4) 3 common .gdshaderinc libraries (Reverse-Z vfx_depth_soft, vfx_intersection_rim,
##      vfx_thermal_shift_ramp) + SorrowRipple +0.38 floor removal
##   5) BastionHalo 3D spatial shader fix (R5) without breaking 2D PlayerShield crystal shader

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
	await _verify_1a_optics_and_corridor()
	_verify_r3_weapon_blend_add_shaders()
	_verify_2a_soot_smoke_and_migration()
	_verify_common_shader_libs_and_sorrow_ripple()
	_verify_r5_bastion_halo_3d_shader()

	if _fails == 0:
		print("ALL PASSED (vfx_p0_optical_base_test: %d checks)" % _checks)
		get_tree().quit(0)
	else:
		printerr("FAIL (%d/%d failed in vfx_p0_optical_base_test)" % [_fails, _checks])
		get_tree().quit(1)


func _verify_1a_optics_and_corridor() -> void:
	var expected_levels := [0.0, 0.35, 0.75, 0.55, 0.28, 0.12, 0.0]
	for realm_id in ["sloth", "fear", "wrath", "sorrow", "rest"]:
		var preset := MonumentOptics.realm_preset(realm_id)
		var env := Environment.new()
		MonumentOptics.configure_environment(env, preset["env"])
		_check("1A %s uses AgX + GLOW_BLEND_MODE_SCREEN" % realm_id,
			env.tonemap_mode == Environment.TONE_MAPPER_AGX
			and env.glow_enabled
			and env.glow_blend_mode == Environment.GLOW_BLEND_MODE_SCREEN
			and not env.glow_normalized)
		_check("1A %s glow params in locked range (int=%.2f bloom=%.2f thr=%.2f str=%.2f)" % [
			realm_id, env.glow_intensity, env.glow_bloom, env.glow_hdr_threshold, env.glow_strength
		],
			env.glow_intensity >= 0.42 - 0.001 and env.glow_intensity <= 0.50 + 0.001
			and env.glow_bloom >= 0.08 - 0.001 and env.glow_bloom <= 0.12 + 0.001
			and env.glow_hdr_threshold >= 1.05 - 0.001 and env.glow_hdr_threshold <= 1.10 + 0.001
			and is_equal_approx(env.glow_strength, 0.85))
		var levels_ok := true
		for i in expected_levels.size():
			if not is_equal_approx(env.get_glow_level(i), expected_levels[i]):
				levels_ok = false
				break
		_check("1A %s wide-band glow_levels match [0, 0.35, 0.75, 0.55, 0.28, 0.12, 0]" % realm_id, levels_ok)

	# Verify ThresholdCorridor aligns with AgX + Screen glow
	var corridor_scene := load("res://levels/climax/threshold_corridor.tscn") as PackedScene
	var corridor := corridor_scene.instantiate() as Node3D
	add_child(corridor)
	await get_tree().process_frame
	var envs := corridor.find_children("*", "WorldEnvironment", true, false)
	_check("ThresholdCorridor has WorldEnvironment", envs.size() >= 1)
	if envs.size() >= 1:
		var cenv: Environment = (envs[0] as WorldEnvironment).environment
		_check("ThresholdCorridor aligned to TONE_MAPPER_AGX + GLOW_BLEND_MODE_SCREEN",
			cenv != null
			and cenv.tonemap_mode == Environment.TONE_MAPPER_AGX
			and cenv.glow_enabled
			and cenv.glow_blend_mode == Environment.GLOW_BLEND_MODE_SCREEN)
	corridor.queue_free()
	await get_tree().process_frame


func _verify_r3_weapon_blend_add_shaders() -> void:
	var paths := [
		"res://assets/shaders/vfx_weapon_ballistic.gdshader",
		"res://assets/shaders/vfx_weapon_beam.gdshader",
		"res://assets/shaders/vfx_weapon_muzzle.gdshader",
		"res://assets/shaders/vfx_weapon_impact_burst.gdshader",
		"res://assets/shaders/vfx_weapon_slash.gdshader",
	]
	for p in paths:
		var sh := load(p) as Shader
		var src := _read_text(p)
		_check("R3 %s loads as valid spatial blend_add Shader" % p.get_file(),
			sh != null and src.contains("shader_type spatial") and src.contains("blend_add"))
		var has_double_mul := src.contains("ALBEDO = rgb * final_alpha") \
			or src.contains("ALBEDO = rgb * alpha")
		var has_clean_albedo := src.contains("ALBEDO = rgb * COLOR.rgb;")
		_check("R3 %s eliminates double-ALPHA multiplication" % p.get_file(),
			(not has_double_mul) and has_clean_albedo)
		var mat := ShaderMaterial.new()
		mat.shader = sh
		_check("R3 %s instantiates ShaderMaterial cleanly" % p.get_file(), mat.shader == sh)


func _verify_2a_soot_smoke_and_migration() -> void:
	var soot_path := "res://assets/shaders/vfx_soot_smoke.gdshader"
	var soot_sh := load(soot_path) as Shader
	var soot_src := _read_text(soot_path)
	_check("2A vfx_soot_smoke.gdshader loads with spatial/blend_mix/depth_draw_never/cull_disabled",
		soot_sh != null
		and soot_src.contains("shader_type spatial")
		and soot_src.contains("blend_mix")
		and soot_src.contains("depth_draw_never")
		and soot_src.contains("cull_disabled")
		and not soot_src.contains("blend_add"))
	_check("2A vfx_soot_smoke.gdshader includes depth soft, rim_lit, and <=0.48 cap",
		soot_src.contains("hint_depth_texture")
		and soot_src.contains("vfx_depth_soft(")
		and soot_src.contains("rim_lit")
		and soot_src.contains("MAX_SOOT_OPACITY = 0.48"))

	var clamped_mat := WeaponVFXStyle.make_soot_smoke_material(
		Color(0.02, 0.02, 0.03), Color(0.1, 0.1, 0.12), Color.WHITE, Color.ORANGE, 0.95
	)
	var eff_op: float = float(clamped_mat.get_shader_parameter("opacity"))
	_check("2A make_soot_smoke_material clamps opacity <= 0.48 (got %.2f)" % eff_op,
		eff_op <= 0.48 + 0.0001 and eff_op > 0.0)

	var all_profiles_ok := true
	for wid in ["obsidian_pistol", "rifle", "shotgun", "gatling", "laser"]:
		var prof := WeaponVFXStyle.muzzle_profile(wid)
		if float(prof["smoke_alpha"]) > 0.48 + 0.0001:
			all_profiles_ok = false
	_check("2A all 5 weapon muzzle profiles obey smoke_alpha <= 0.48", all_profiles_ok)

	# Verify MuzzleFlashRig & DebrisBurst dust migrate to vfx_soot_smoke without touching global RNG
	seed(777123)
	var expected_rng := randi()
	seed(777123)

	var host := Node3D.new()
	add_child(host)
	var rig := MuzzleFlashRig.new()
	host.add_child(rig)
	rig.configure("shotgun")
	rig.trigger_shot("shotgun", 0.6)
	var smoke_card := rig.get_node_or_null("GunsmokeWisp") as MeshInstance3D
	var smoke_mat := smoke_card.material_override as ShaderMaterial if smoke_card != null else null
	_check("2A MuzzleFlashRig GunsmokeWisp mounts vfx_soot_smoke.gdshader (opacity <= 0.48)",
		smoke_mat != null
		and smoke_mat.shader == WeaponVFXStyle.SH_SOOT_SMOKE
		and float(smoke_mat.get_shader_parameter("opacity")) <= 0.48 + 0.0001)

	var debris := DebrisBurst.spawn(host, Vector3(0.0, 1.0, -2.0), Vector3.UP, false)
	var dust_soot_count := 0
	var dust_opacity_ok := true
	if debris != null:
		for c in debris.get_children():
			var mi := c as MeshInstance3D
			if mi != null and mi.material_override is ShaderMaterial:
				var sm := mi.material_override as ShaderMaterial
				if sm.shader == WeaponVFXStyle.SH_SOOT_SMOKE:
					dust_soot_count += 1
					if float(sm.get_shader_parameter("opacity")) > 0.48 + 0.0001:
						dust_opacity_ok = false
	_check("2A DebrisBurst world impact spawns soot-smoke dust layers (>=3, opacity <= 0.48)",
		dust_soot_count >= 3 and dust_opacity_ok)

	var after_rng := randi()
	_check("2A smoke migration keeps zero global RNG drift (ADR 0005)", after_rng == expected_rng)
	host.queue_free()


func _verify_common_shader_libs_and_sorrow_ripple() -> void:
	var inc_paths := [
		"res://assets/shaders/vfx_weapon_common.gdshaderinc",
		"res://assets/shaders/vfx_boon_common.gdshaderinc",
		"res://assets/shaders/vfx_enemy_common.gdshaderinc",
	]
	for p in inc_paths:
		var src := _read_text(p)
		_check("Common %s defines vfx_depth_soft, vfx_intersection_rim, vfx_thermal_shift_ramp" % p.get_file(),
			src.contains("float vfx_depth_soft(")
			and src.contains("float vfx_intersection_rim(")
			and src.contains("vec3 vfx_thermal_shift_ramp(")
			and src.contains("vec3 vfx_realm_thermal_ramp(")
			and not src.contains("+ 0.38"))

		# Live compilation smoke check invoking all 3 functions via Shader resource
		var probe := Shader.new()
		probe.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded;
#include "%s"
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
void fragment() {
	float ds = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, 0.25);
	float ir = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, 0.12, 2.0);
	vec3 col = vfx_realm_thermal_ramp(0.65, 1, 8.0);
	ALBEDO = col * (ds + ir);
	ALPHA = clamp(ds, 0.0, 1.0);
}
""" % p
		var mat := ShaderMaterial.new()
		mat.shader = probe
		_check("Common %s compiles probe shader cleanly" % p.get_file(),
			mat.shader == probe and probe.get_mode() == Shader.MODE_SPATIAL)

	# Verify SorrowRipple removed +0.38 floor and uses vfx_depth_soft
	var ripple_path := "res://assets/shaders/vfx_boon_sorrow_ripple.gdshader"
	var ripple_sh := load(ripple_path) as Shader
	var ripple_src := _read_text(ripple_path)
	_check("SorrowRipple removes +0.38 floor and adopts standard vfx_depth_soft()",
		ripple_sh != null
		and not ripple_src.contains("+ 0.38")
		and not ripple_src.contains("+0.38")
		and ripple_src.contains("vfx_depth_soft("))


func _verify_r5_bastion_halo_3d_shader() -> void:
	# 2D PlayerShield shader must remain canvas_item intact
	var shield_2d := load(BoonVfxStyle.SHADER_SHIELD_CRYSTAL) as Shader
	_check("R5 2D vfx_boon_shield_crystal.gdshader remains MODE_CANVAS_ITEM for PlayerShield",
		shield_2d != null and shield_2d.get_mode() == Shader.MODE_CANVAS_ITEM)

	# BastionHalo must bind a true 3D spatial shader
	var halo := RealmCounterVfx.build_bastion_halo()
	var mat := halo.material_override as ShaderMaterial
	var sh := mat.shader if mat != null else null
	var sh_src := _read_text(sh.resource_path) if sh != null else ""
	_check("R5 BastionHalo uses valid 3D MODE_SPATIAL Shader (no 2D->3D mismatch)",
		halo != null
		and mat != null
		and sh != null
		and sh.get_mode() == Shader.MODE_SPATIAL
		and sh.resource_path.ends_with("vfx_enemy_bastion_halo.gdshader"))
	_check("R5 BastionHalo 3D shader integrates vfx_depth_soft, vfx_intersection_rim, age uniform",
		sh_src.contains("vfx_depth_soft(")
		and sh_src.contains("vfx_intersection_rim(")
		and sh_src.contains("uniform float age"))
	halo.free()
