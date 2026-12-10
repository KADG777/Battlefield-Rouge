extends Node
## Headless regression test for Sorrow Ultra-1 Architecture & S1/S2/S3 Presets.

var _fails := 0


func _ready() -> void:
	await _verify_preset_switching()
	await _verify_scene("res://maps/realms/sorrow_1.tscn", "S1", false)
	await _verify_scene("res://maps/realms/sorrow_2.tscn", "S2", false)
	await _verify_scene("res://maps/realms/sorrow_boss.tscn", "S3", true)
	MonumentOptics.set_sorrow_style_override("")

	if _fails == 0:
		print("ALL PASSED (sorrow_arch_exp_test)")
		get_tree().quit(0)
	else:
		print("FAIL (%d failed in sorrow_arch_exp_test)" % _fails)
		get_tree().quit(1)


func _check(label: String, ok: bool) -> void:
	if ok:
		print("  ok: " + label)
	else:
		_fails += 1
		printerr("  FAIL: " + label)


func _verify_preset_switching() -> void:
	var motifs: Dictionary = {}
	for sid in ["S1", "S2", "S3"]:
		MonumentOptics.set_sorrow_style_override(sid)
		var p := MonumentOptics.sorrow_style_preset("", false)
		_check("preset %s resolves active_sorrow_style" % sid, MonumentOptics.active_sorrow_style() == sid)
		_check("preset %s has style_id and motif" % sid, p.get("style_id", "") == sid and str(p.get("motif", "")) != "")
		motifs[str(p.get("motif", ""))] = true
	_check("all 3 presets have distinct architectural motifs", motifs.size() == 3)
	MonumentOptics.set_sorrow_style_override("")


func _verify_scene(scene_path: String, style_id: String, is_boss: bool) -> void:
	MonumentOptics.set_sorrow_style_override(style_id)
	var packed := load(scene_path) as PackedScene
	var stage := packed.instantiate() as RealmStage
	add_child(stage)
	await get_tree().process_frame
	await get_tree().process_frame

	var realm := stage.geometry as SorrowRealm
	var tag := "%s[%s]" % [scene_path.get_file().get_basename(), style_id]
	_check(tag + " has SorrowRealm geometry", realm != null)
	_check(tag + " uses AgX + Sky IBL + SSR 128",
		realm.mirror_environment.tonemap_mode == Environment.TONE_MAPPER_AGX
		and realm.mirror_environment.ambient_light_source == Environment.AMBIENT_SOURCE_SKY
		and realm.mirror_environment.sky != null
		and realm.mirror_environment.ssr_enabled
		and realm.mirror_environment.ssr_max_steps == 128)

	var probes := realm.find_children("*", "ReflectionProbe", true, false)
	_check(tag + " installs ReflectionProbe", probes.size() >= 1)

	var sorrow_stone_count := 0
	var old_flooded_count := 0
	var missing_uv_count := 0
	for n in realm.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.material_override is ShaderMaterial:
			var sm := mi.material_override as ShaderMaterial
			if sm.shader != null:
				var sp := sm.shader.resource_path
				if sp.ends_with("sorrow_monument_stone.gdshader"):
					sorrow_stone_count += 1
					if mi.mesh is ArrayMesh and mi.mesh.get_surface_count() > 0:
						var arrays := (mi.mesh as ArrayMesh).surface_get_arrays(0)
						if arrays[Mesh.ARRAY_TEX_UV] == null or (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).is_empty():
							missing_uv_count += 1
				elif sp.ends_with("flooded_stone.gdshader"):
					old_flooded_count += 1

	_check(tag + " applies sorrow_monument_stone shader", sorrow_stone_count >= 2)
	_check(tag + " has zero legacy flooded_stone surfaces", old_flooded_count == 0)
	_check(tag + " all sorrow_monument_stone meshes have valid UVs", missing_uv_count == 0)

	if is_boss:
		var half_palace := realm.find_child("HalfPalace", true, false) as MeshInstance3D
		var rockfall := realm.find_child("Rockfall", true, false) as MeshInstance3D
		_check(tag + " HalfPalace uses sorrow_monument_stone",
			half_palace != null and half_palace.material_override is ShaderMaterial
			and (half_palace.material_override as ShaderMaterial).shader.resource_path.ends_with("sorrow_monument_stone.gdshader"))
		_check(tag + " Rockfall uses sorrow_monument_stone",
			rockfall != null and rockfall.material_override is ShaderMaterial
			and (rockfall.material_override as ShaderMaterial).shader.resource_path.ends_with("sorrow_monument_stone.gdshader"))
	else:
		var proc_stone := realm.find_child("ProcessionStone", true, false) as MeshInstance3D
		_check(tag + " ProcessionStone uses sorrow_monument_stone",
			proc_stone != null and proc_stone.material_override is ShaderMaterial
			and (proc_stone.material_override as ShaderMaterial).shader.resource_path.ends_with("sorrow_monument_stone.gdshader"))

	# Live tidal water_level and deprivation wetness propagation
	realm.set_water_level(1.12)
	var sample_node := realm.find_child("HalfPalace" if is_boss else "ProcessionStone", true, false) as MeshInstance3D
	var sample_mat := sample_node.material_override as ShaderMaterial
	_check(tag + " propagates live water_level uniform",
		is_equal_approx(float(sample_mat.get_shader_parameter("water_level")), 1.12))
	realm.set_deprivation(true)
	_check(tag + " propagates deprivation wetness=0",
		is_equal_approx(float(sample_mat.get_shader_parameter("wetness")), 0.0))
	realm.set_deprivation(false)
	_check(tag + " restores wetness=1 on undep",
		is_equal_approx(float(sample_mat.get_shader_parameter("wetness")), 1.0))

	stage.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
