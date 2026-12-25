extends Node
## Regression test for final Boss stage protagonist shatter -> reassembly:
## verifies canonical protagonist model/materials, third-person head visibility
## during Phase.STAND, idle-stance settle, hand grip blendshape preservation,
## Mind Blade restoration, post-kintsugi revival parity, and _exit_tree cleanup.

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	print("%s %s%s" % ["PASS" if ok else "FAIL", label, (" [" + detail + "]") if detail != "" else ""])
	if not ok:
		_failures += 1


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _material_matches_crystal(mat: ShaderMaterial) -> bool:
	if mat == null or mat.shader != KintsugiFlow.SHADER:
		return false
	for param in BodyFracture.MATERIAL_PARAMETERS:
		var expected: Variant = BodyFracture.CRYSTAL.get_shader_parameter(param)
		var actual: Variant = mat.get_shader_parameter(param)
		if actual is Color and expected is Color:
			if not (actual as Color).is_equal_approx(expected as Color):
				return false
		elif actual is float and expected is float:
			if not is_equal_approx(float(actual), float(expected)):
				return false
		elif actual != expected:
			return false
	return true


func _all_parts_kintsugi(frac: BodyFracture) -> bool:
	for entry: Dictionary in frac.source_meshes.values():
		var mat: Variant = entry.node.material_override
		if not (mat is ShaderMaterial) or not _material_matches_crystal(mat as ShaderMaterial):
			return false
	return frac.source_meshes.size() == 11


func _blend_weight(mesh: MeshInstance3D, shape_name: StringName) -> float:
	var idx := mesh.find_blend_shape_by_name(shape_name)
	return mesh.get_blend_shape_value(idx) if idx >= 0 else -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var corridor := preload("res://levels/climax/threshold_corridor.tscn").instantiate()
	add_child(corridor)
	var player: Player = corridor.player
	player.equip_weapon("rifle", 1, "", 0)
	player.fragments.restore([0, 1, 2, 3])
	player.fragments.configure_deprivation([0, 1, 2, 3])
	var body := player.get_node("ShadowBody") as ProtagonistBody
	var frac := body.fracture as BodyFracture
	body.set_fracture_level(4)
	body._run_blend = 0.85
	await _frames(4)
	await get_tree().process_frame

	# 1. Trigger shatter while moving with rifle equipped.
	player.position.z = -4.2
	await _frames(3)
	var seq: BodyReassembly = corridor.reassembly
	var body_pose := body._skeleton.get_node("BodyPose") as SkeletonModifier3D
	_check(
		"shatter settles to upright idle and suspends weapon BodyPose",
		seq.phase == BodyReassembly.Phase.SHATTER
			and is_zero_approx(body._run_blend)
			and not body_pose.active
			and is_zero_approx(float(body._tree.get("parameters/upper/blend_amount"))),
		"phase=%d run=%.2f pose=%s" % [seq.phase, body._run_blend, str(body_pose.active)]
	)
	_check(
		"all 56 shatter shards sync crystal material parameters from protagonist_crystal_material.tres",
		seq.seam_materials.size() == 56 and seq.seam_materials.all(_material_matches_crystal)
	)

	# 2. Skip monologue early during SHATTER and verify camera snaps to low framing for REBUILD.
	seq.skip_dialogue()
	_check(
		"skipping during SHATTER snaps camera to low rebuild framing",
		seq.phase == BodyReassembly.Phase.REBUILD
			and player.view_camera.global_position.distance_to(player.global_position + Vector3(0.45, 0.22, 1.25)) < 0.05
	)
	seq._process(3.3)
	await _frames(2)
	var head_mesh: MeshInstance3D = frac.source_meshes["head"].node
	var forearm_l: MeshInstance3D = frac.source_meshes["forearm_L"].node
	var forearm_r: MeshInstance3D = frac.source_meshes["forearm_R"].node
	_check(
		"Phase.STAND shows complete headed third-person protagonist",
		seq.phase == BodyReassembly.Phase.STAND
			and body.visible
			and body.third_person_visible
			and head_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
		"phase=%d vis=%s 3p=%s head_shadow=%d" % [seq.phase, str(body.visible), str(body.third_person_visible), head_mesh.cast_shadow]
	)
	_check(
		"all 11 reassembled body parts sync canonical crystal optics",
		_all_parts_kintsugi(frac)
	)
	var kintsugi_src := KintsugiFlow.SHADER.code
	var fracture_src := BodyFracture.FRACTURE_SHADER.code
	var uses_voronoi_not_wireframe := (
		kintsugi_src.contains("crystal_fissure.gdshaderinc")
		and fracture_src.contains("crystal_fissure.gdshaderinc")
		and kintsugi_src.contains("eval_crystal_fissure")
		and not kintsugi_src.contains("CUSTOM0")
	)
	var all_original_meshes := true
	var all_rest_matrices_match := true
	for part: String in frac.source_meshes:
		var entry: Dictionary = frac.source_meshes[part]
		var mesh_node := entry.node as MeshInstance3D
		if mesh_node.mesh != entry.original_mesh or mesh_node.mesh.resource_name.contains("_FacetSeams"):
			all_original_meshes = false
		var mat := mesh_node.material_override as ShaderMaterial
		var expected_xf := (entry.material as ShaderMaterial).get_shader_parameter("rest_from_world") as Transform3D
		var actual_xf := mat.get_shader_parameter("rest_from_world") as Transform3D
		if not is_equal_approx(float(mat.get_shader_parameter("crack_level")), KintsugiFlow.CRACK_LEVEL) \
				or not is_equal_approx(float(mat.get_shader_parameter("restored")), 1.0) \
				or not actual_xf.is_equal_approx(expected_xf):
			all_rest_matrices_match = false
	_check(
		"reassembled kintsugi uses shared Voronoi fracture fissures in rest space instead of triangle-edge seam_mesh wireframe",
		uses_voronoi_not_wireframe and all_original_meshes and all_rest_matrices_match,
		"voronoi=%s orig_mesh=%s rest_xf=%s" % [str(uses_voronoi_not_wireframe), str(all_original_meshes), str(all_rest_matrices_match)]
	)
	_check(
		"forearms keep authored protagonist_hands meshes and rifle grip blendshape without FacetSeams expansion",
		forearm_l.mesh.resource_name.contains("protagonist_hands")
			and forearm_r.mesh.resource_name.contains("protagonist_hands")
			and not forearm_l.mesh.resource_name.contains("_FacetSeams")
			and not forearm_r.mesh.resource_name.contains("_FacetSeams")
			and is_equal_approx(_blend_weight(forearm_l, &"FitRifle"), 1.0)
			and is_equal_approx(_blend_weight(forearm_r, &"FitRifle"), 1.0),
		"l=%s r=%s fitL=%.2f fitR=%.2f" % [forearm_l.mesh.resource_name, forearm_r.mesh.resource_name, _blend_weight(forearm_l, &"FitRifle"), _blend_weight(forearm_r, &"FitRifle")]
	)

	# 3. Advance past 78% of Phase.STAND into Phase.COMPLETE.
	seq._process(1.3)
	_check(
		"head returns to SHADOWS_ONLY before FPS camera handoff",
		not body.third_person_visible and head_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	)
	seq._process(0.4)
	await _frames(2)
	var vis_shards := 0
	for f in frac.fragments:
		if (f.node as MeshInstance3D).visible:
			vis_shards += 1
	_check(
		"Phase.COMPLETE restores FPS camera, BodyPose, weapon, melee blade, and clean 24-bone rig",
		seq.phase == BodyReassembly.Phase.COMPLETE
			and body.visible
			and not body.third_person_visible
			and body_pose.active
			and player.view_camera.transform.is_equal_approx(Transform3D.IDENTITY)
			and player.weapon.visible
			and player.melee.visible
			and frac.fracture_level == 0
			and vis_shards == 0
			and frac._skeleton.get_bone_count() == 24
			and seq.pieces.is_empty(),
		"phase=%d pose=%s w=%s m=%s frac=%d shards=%d" % [seq.phase, str(body_pose.active), str(player.weapon.visible), str(player.melee.visible), frac.fracture_level, vis_shards]
	)

	# 4. Post-kintsugi revival in final Boss stage must restore Kintsugi instead of fracture level 3,
	# and keep the detached Pride crown + glare layer hidden through SOLIDIFY and completion.
	var crown := player.get_node("CrownVoiceSystem") as CrownVoiceSystem
	crown.set_fracture_level(4)
	crown.set_cinematic_hidden(true)
	corridor._start_revive_cinematic(&"combat")
	await _frames(2)
	var revive: PlayerReviveSequence = corridor.revive_sequence
	_check("revive sequence starts after kintsugi", is_instance_valid(revive) and is_instance_valid(revive.shatter))
	if is_instance_valid(revive) and is_instance_valid(revive.shatter):
		revive.shatter._physics_process(0.5)
		revive.shatter._physics_process(1.2)
		revive.shatter._physics_process(0.6)
		await _frames(2)
	var crown_hidden_in_solidify := false
	if is_instance_valid(revive) and is_instance_valid(revive.reassembly):
		revive.reassembly._physics_process(0.4)
		revive.reassembly._physics_process(1.3)
		crown_hidden_in_solidify = not crown.visible and not crown.layer.visible
		revive.reassembly._physics_process(0.5)
		revive.reassembly._physics_process(0.8)
		await _frames(2)
	var post_revive_shards := 0
	for f in frac.fragments:
		if (f.node as MeshInstance3D).visible:
			post_revive_shards += 1
	_check(
		"post-kintsugi revival restores canonical Kintsugi protagonist and keeps detached crown hidden",
		not is_instance_valid(corridor.revive_sequence)
			and frac.fracture_level == 0
			and post_revive_shards == 0
			and body.get_node_or_null("KintsugiFlow") is KintsugiFlow
			and _all_parts_kintsugi(frac)
			and player.melee.visible
			and head_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			and crown_hidden_in_solidify
			and not crown.visible
			and not crown.layer.visible,
		"frac=%d shards=%d flow=%s melee=%s head=%d crown_solidify=%s crown_vis=%s glare=%s" % [
			frac.fracture_level, post_revive_shards, str(body.get_node_or_null("KintsugiFlow")),
			str(player.melee.visible), head_mesh.cast_shadow, str(crown_hidden_in_solidify),
			str(crown.visible), str(crown.layer.visible),
		]
	)

	# 5. Premature _exit_tree mid-cutscene restores player controls, BodyPose, and visibility.
	var p2 := preload("res://actors/player/player.tscn").instantiate() as Player
	add_child(p2)
	var b2 := p2.get_node("ShadowBody") as ProtagonistBody
	b2.set_fracture_level(4)
	var seq2 := BodyReassembly.new()
	seq2.setup(p2)
	add_child(seq2)
	await _frames(2)
	seq2.begin()
	var pose2 := b2._skeleton.get_node("BodyPose") as SkeletonModifier3D
	remove_child(seq2)
	seq2.free()
	_check(
		"premature exit mid-reassembly restores BodyPose, head shadow mode, weapon, melee, and process_mode",
		pose2.active
			and not b2.third_person_visible
			and b2.visible
			and p2.weapon.visible
			and p2.melee.visible
			and p2.process_mode != Node.PROCESS_MODE_DISABLED
	)
	p2.free()

	corridor.free()
	await _frames(2)
	OS.delay_msec(200)
	print("ALL PASSED (%d checks)" % _checks if _failures == 0 else "FAIL (%d/%d)" % [_failures, _checks])
	get_tree().quit(0 if _failures == 0 else 1)
