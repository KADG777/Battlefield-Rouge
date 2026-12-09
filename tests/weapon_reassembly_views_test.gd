extends Node3D
## Automated regression suite covering universal crystal weapon reassembly reload
## across all 5 weapons (obsidian_pistol, laser, rifle, shotgun, gatling),
## camera near-plane & crosshair sightline clearance, LeftGrip immutability,
## live reload cycles, Laser/Gatling thermal visuals, and WeaponAspectVisuals
## compatibility.

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const ALL_WEAPONS := ["obsidian_pistol", "laser", "rifle", "shotgun", "gatling"]
const NEW_VIEWS := ["laser", "rifle", "shotgun", "gatling"]
const TRANSFORM_EPS := 0.0001

var _checks := 0
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.create_timer(60.0).timeout.connect(func():
		push_error("WEAPON_REASSEMBLY_VIEWS_TEST TIMEOUT")
		tree.quit(2)
	)

	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.weapon.set_process(false)
	player.melee.set_process(false)
	await _frames(2)

	await _test_all_five_reassembly_and_sightline(player)
	await _test_live_reload_cycles(player)
	await _test_laser_and_gatling_thermal_visuals(player)
	await _test_aspect_visuals_compatibility(player)

	remove_child(player)
	player.queue_free()
	await _frames(2)
	print("weapon_reassembly_views_test: %d/%d passed" % [_checks - _failures, _checks])
	tree.quit(0 if _failures == 0 else 1)


func _check(label: String, passed: bool, detail: String = "") -> void:
	_checks += 1
	if passed:
		print("PASS %s" % label)
	else:
		_failures += 1
		printerr("FAIL %s%s" % [label, "" if detail.is_empty() else " :: " + detail])


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _transform_max_delta(a: Transform3D, b: Transform3D) -> float:
	var d := a.origin.distance_to(b.origin)
	d = maxf(d, a.basis.x.distance_to(b.basis.x))
	d = maxf(d, a.basis.y.distance_to(b.basis.y))
	d = maxf(d, a.basis.z.distance_to(b.basis.z))
	return d


func _collect_animated_meshes(view: Node3D) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if view.get("_pieces") != null:
		var pieces: Array = view.get("_pieces")
		for item in pieces:
			if item is MeshInstance3D:
				result.append(item as MeshInstance3D)
			elif item is CrystalReassemblyUtil.PieceSpec and item.node is MeshInstance3D:
				result.append(item.node as MeshInstance3D)
	return result


func _collect_dust_shards(view: Node3D) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if view.get("_dust") != null:
		for item in view.get("_dust"):
			if item is MeshInstance3D:
				result.append(item as MeshInstance3D)
	return result


func _projected_ndc(cam: Camera3D, world_pos: Vector3) -> Dictionary:
	var cam_local := cam.global_transform.affine_inverse() * world_pos
	var vp_size := Vector2(get_viewport().get_visible_rect().size)
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1280.0, 720.0)
	var aspect := vp_size.x / vp_size.y
	var half_tan := tan(deg_to_rad(cam.fov) * 0.5)
	var depth := -cam_local.z
	var ndc := Vector2(INF, INF)
	if depth > 0.0001:
		ndc = Vector2(
			cam_local.x / (depth * half_tan * aspect),
			cam_local.y / (depth * half_tan)
		)
	return {"local_z": cam_local.z, "ndc": ndc}


func _test_all_five_reassembly_and_sightline(player: Player) -> void:
	for wid in ALL_WEAPONS:
		var equipped := player.equip_weapon(wid, 1)
		await _frames(1)
		var view: Node3D = player.weapon._view
		_check("%s equips with valid view" % wid, equipped and is_instance_valid(view))
		_check(
			"%s view implements set_reassembly_progress and reset_fire_feedback" % wid,
			view.has_method("set_reassembly_progress") and view.has_method("reset_fire_feedback")
		)

		var pieces := _collect_animated_meshes(view)
		_check("%s exposes animated piece meshes (%d)" % [wid, pieces.size()], pieces.size() >= 3)

		var rest_transforms: Array[Transform3D] = []
		var rest_centers_world: Array[Vector3] = []
		for mi in pieces:
			rest_transforms.append(mi.transform)
			rest_centers_world.append(mi.global_transform * mi.get_aabb().get_center())

		var left_grip := view.get_node_or_null("LeftGrip") as Node3D
		var rest_lg_local := Transform3D.IDENTITY
		var rest_lg_global := Transform3D.IDENTITY
		if wid != "obsidian_pistol":
			_check("%s has LeftGrip node" % wid, left_grip != null)
			if left_grip != null:
				rest_lg_local = left_grip.transform
				rest_lg_global = left_grip.global_transform

		view.set_reassembly_progress(0.5)
		await _frames(1)

		var max_disp := 0.0
		var worst_z := -INF
		var min_ndc_dist := INF
		var worst_piece := ""
		for i in pieces.size():
			var mi := pieces[i]
			var center_world := mi.global_transform * mi.get_aabb().get_center()
			var disp := center_world.distance_to(rest_centers_world[i])
			max_disp = maxf(max_disp, disp)
			var proj := _projected_ndc(player.view_camera, center_world)
			var lz: float = proj["local_z"]
			var ndc: Vector2 = proj["ndc"]
			var ndc_dist := ndc.length()
			if lz > worst_z:
				worst_z = lz
			if ndc_dist < min_ndc_dist:
				min_ndc_dist = ndc_dist
				worst_piece = "%s(z=%.3f,ndc=(%.3f,%.3f))" % [mi.name, lz, ndc.x, ndc.y]

		_check(
			"%s progress=0.5 shows clear disassembly (>0.02m)" % wid,
			max_disp > 0.02,
			"max_disp=%.4f" % max_disp
		)
		_check(
			"%s progress=0.5 stays in front of near clip (z < -0.04)" % wid,
			worst_z < -0.04,
			"worst_z=%.4f" % worst_z
		)
		_check(
			"%s progress=0.5 clears center crosshair (ndc dist > 0.08)" % wid,
			min_ndc_dist > 0.08,
			"min_ndc_dist=%.4f piece=%s" % [min_ndc_dist, worst_piece]
		)

		if left_grip != null:
			var lg_local_err := _transform_max_delta(left_grip.transform, rest_lg_local)
			var lg_global_err := _transform_max_delta(left_grip.global_transform, rest_lg_global)
			_check(
				"%s LeftGrip unchanged during disassembly" % wid,
				lg_local_err < TRANSFORM_EPS and lg_global_err < TRANSFORM_EPS,
				"local=%.6f global=%.6f" % [lg_local_err, lg_global_err]
			)

		var dust := _collect_dust_shards(view)
		var any_dust_visible := false
		for bit in dust:
			if bit.visible:
				any_dust_visible = true
				break
		_check("%s dust ring visible at progress=0.5" % wid, dust.size() > 0 and any_dust_visible)

		view.set_reassembly_progress(1.0)
		await _frames(1)

		var max_rest_err := 0.0
		for i in pieces.size():
			max_rest_err = maxf(max_rest_err, _transform_max_delta(pieces[i].transform, rest_transforms[i]))
		_check(
			"%s progress=1.0 restores exact rest transforms" % wid,
			max_rest_err < TRANSFORM_EPS,
			"max_rest_err=%.6f" % max_rest_err
		)

		var any_dust_left := false
		for bit in dust:
			if bit.visible:
				any_dust_left = true
				break
		_check("%s dust ring hides at progress=1.0" % wid, not any_dust_left)

		if wid == "rifle":
			var core := view.get_node_or_null("ReassemblyDust/ReassemblyCore") as MeshInstance3D
			view.set_reassembly_progress(0.5)
			var core_mid := core != null and core.visible
			view.set_reassembly_progress(1.0)
			var core_rest := core != null and not core.visible
			_check("rifle inner ReassemblyCore shows mid-reload and hides at rest", core_mid and core_rest)

		if view.has_method("kick_fire"):
			view.kick_fire()
			var muzzle_light := view.get_node_or_null("Muzzle/MuzzleLight") as OmniLight3D
			var light_on := muzzle_light != null and muzzle_light.visible and muzzle_light.light_energy > 0.0
			view.reset_fire_feedback(false)
			var light_off := muzzle_light != null and not muzzle_light.visible
			var post_reset_err := 0.0
			for i in pieces.size():
				post_reset_err = maxf(post_reset_err, _transform_max_delta(pieces[i].transform, rest_transforms[i]))
			_check(
				"%s kick_fire flashes MuzzleLight and reset_fire_feedback restores rest" % wid,
				light_on and light_off and post_reset_err < TRANSFORM_EPS,
				"on=%s off=%s err=%.6f" % [light_on, light_off, post_reset_err]
			)


func _test_live_reload_cycles(player: Player) -> void:
	for wid in NEW_VIEWS:
		player.equip_weapon(wid, 1)
		await _frames(1)
		var w := player.weapon
		var view: Node3D = w._view
		w.trigger_enabled = true
		var cap := w.magazine_capacity()
		w.ammo = 1
		if w.reserve >= 0:
			w.reserve = maxi(w.reserve, cap * 2)

		var pieces := _collect_animated_meshes(view)
		var rest_transforms: Array[Transform3D] = []
		for mi in pieces:
			rest_transforms.append(mi.transform)

		w.try_reload()
		_check("%s live reload enters reloading state" % wid, w.is_reloading())

		var saw_mid_progress := false
		var steps := 0
		while w.is_reloading() and steps < 120:
			w._process(0.05)
			if view.has_method("_process"):
				view._process(0.05)
			var p := float(view.get("reassembly_progress"))
			if p > 0.1 and p < 0.9:
				saw_mid_progress = true
			steps += 1

		var final_p := float(view.get("reassembly_progress"))
		var max_err := 0.0
		for i in pieces.size():
			max_err = maxf(max_err, _transform_max_delta(pieces[i].transform, rest_transforms[i]))

		_check(
			"%s live reload finishes, refills ammo, reaches progress=1.0, and restores rest" % wid,
			not w.is_reloading()
			and saw_mid_progress
			and w.ammo == cap
			and is_equal_approx(final_p, 1.0)
			and max_err < TRANSFORM_EPS,
			"reloading=%s mid=%s ammo=%d/%d p=%.4f err=%.6f" % [
				w.is_reloading(), saw_mid_progress, w.ammo, cap, final_p, max_err
			]
		)


func _test_laser_and_gatling_thermal_visuals(player: Player) -> void:
	player.equip_weapon("laser", 1)
	await _frames(1)
	var laser_view: Node3D = player.weapon._view
	var left_brace := laser_view.find_child("Left_Prism_Brace", true, false) as Node3D
	var right_brace := laser_view.find_child("Right_Prism_Brace", true, false) as Node3D
	var rest_l := left_brace.transform
	var rest_r := right_brace.transform

	laser_view.set_thermal_state(1.0, 1.0, true)
	var thermal_fx := laser_view.get_node_or_null("BeamThermalFX") as Node3D
	var thermal_light := thermal_fx.get_node_or_null("ThermalLight") as OmniLight3D if thermal_fx != null else null
	var plumes_visible := 0
	if thermal_fx != null:
		for child in thermal_fx.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).visible:
				plumes_visible += 1

	var l_dx := left_brace.position.x - rest_l.origin.x
	var r_dx := right_brace.position.x - rest_r.origin.x
	_check(
		"LaserView overheat shows thermal light, 6 vent plumes, and outward prism brace flare",
		thermal_light != null and thermal_light.visible and thermal_light.light_energy > 1.5
		and plumes_visible == 6
		and l_dx < -0.012 and r_dx > 0.012,
		"light=%s plumes=%d l_dx=%.4f r_dx=%.4f" % [
			thermal_light.light_energy if thermal_light != null else -1.0,
			plumes_visible, l_dx, r_dx
		]
	)

	laser_view.set_thermal_state(0.0, 0.0, false)
	var plumes_after := 0
	if thermal_fx != null:
		for child in thermal_fx.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).visible:
				plumes_after += 1
	var brace_err := maxf(
		_transform_max_delta(left_brace.transform, rest_l),
		_transform_max_delta(right_brace.transform, rest_r)
	)
	_check(
		"LaserView cooldown hides plumes & light and restores exact prism brace rest",
		thermal_light != null and not thermal_light.visible
		and plumes_after == 0
		and brace_err < TRANSFORM_EPS,
		"light_vis=%s plumes=%d brace_err=%.6f" % [
			thermal_light.visible if thermal_light != null else true,
			plumes_after, brace_err
		]
	)

	player.equip_weapon("gatling", 1)
	await _frames(1)
	var gatling_view: Node3D = player.weapon._view
	gatling_view.set_thermal_state(1.0, 1.0, true)
	var g_fx := gatling_view.get_node_or_null("BeamThermalFX") as Node3D
	var g_light := g_fx.get_node_or_null("ThermalLight") as OmniLight3D if g_fx != null else null
	_check(
		"GatlingView overheat activates BeamThermalFX core light",
		g_light != null and g_light.visible and g_light.light_energy > 1.0
	)
	gatling_view.set_thermal_state(0.0, 0.0, false)
	_check(
		"GatlingView cooldown turns off BeamThermalFX core light",
		g_light != null and not g_light.visible
	)


func _test_aspect_visuals_compatibility(player: Player) -> void:
	for wid in NEW_VIEWS:
		player.equip_weapon(wid, 1)
		await _frames(1)
		var view: Node3D = player.weapon._view
		var specs := WeaponAspectCatalog.aspects_for_weapon(wid)
		_check("%s has 3 aspects for visual compatibility check" % wid, specs.size() == 3)
		for spec in specs:
			WeaponAspectVisuals.apply_to_view(view, wid, spec.id, 3 if not spec.is_original() else 1)
			var applied := str(view.get_meta(&"applied_aspect_id", ""))
			_check("%s applies aspect %s cleanly" % [wid, spec.id], applied == spec.id)

			if wid == "rifle" and not spec.is_original():
				var split_names := ["Rifle_Magazine", "Rifle_TopRail", "Rifle_BarrelFront", "Rifle_Chassis"]
				var all_skinned := true
				for sn in split_names:
					var mi := view.find_child(sn, true, false) as MeshInstance3D
					if mi == null or mi.mesh == null or mi.get_surface_override_material(0) == null:
						all_skinned = false
						break
				var ak_leftover := view.find_child("AK", true, false)
				_check(
					"RifleView split meshes receive %s overrides with AK removed" % spec.id,
					all_skinned and ak_leftover == null
				)

		# Restore original aspect and verify FX containers were never polluted with aspect meta
		WeaponAspectVisuals.apply_to_view(view, wid, specs[0].id, 1)
		var dust_root := view.get_node_or_null("ReassemblyDust")
		var fx_clean := true
		if dust_root != null:
			for c in dust_root.find_children("*", "MeshInstance3D", true, false):
				if c.has_meta(WeaponAspectVisuals.META_ORIGINAL_MATS):
					fx_clean = false
		var thermal_root := view.get_node_or_null("BeamThermalFX")
		if thermal_root != null:
			for c in thermal_root.find_children("*", "MeshInstance3D", true, false):
				if c.has_meta(WeaponAspectVisuals.META_ORIGINAL_MATS):
					fx_clean = false
		_check("%s ReassemblyDust and BeamThermalFX remain ignored by WeaponAspectVisuals" % wid, fx_clean)
