extends Node
## Headless regression tests for the StasisHub 3D Astral Archive Book Lectern:
## 1) Old 4 pastel pillars (Pillar0..Pillar3) are completely removed.
## 2) Open Astral Tome, 4 bound realm volumes, elevated nameplate, and Jolt collider are built.
## 3) Low profile leaves the KeepsakeCabinet sightline completely unobstructed.
## 4) MetaProgression.archive_snapshot() drives dormant -> visited -> defeated -> reconciled states.
## 5) Approaching the lectern shows prompt and opens/closes StasisArchiveModal cleanly.

const HUB_SCENE := preload("res://levels/stasis_hub/stasis_hub.tscn")

var _failed := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _run_all()
	get_tree().quit(0 if _failed == 0 else 1)


func _check(label: String, ok: bool) -> void:
	if ok:
		print("[PASS] %s" % label)
	else:
		_failed += 1
		push_error("[FAIL] %s" % label)


func _frames(count := 3) -> void:
	for _i in count:
		await get_tree().process_frame


func _physics_frames(count := 3) -> void:
	for _i in count:
		await get_tree().physics_frame


func _run_all() -> void:
	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()

	var hub := HUB_SCENE.instantiate() as StasisHub
	add_child(hub)
	await _frames(4)
	await _physics_frames(3)

	var stele := hub.get_node("ArchiveStele") as Node3D
	var lectern := stele.get_node_or_null("ArchiveLectern") as ArchiveLectern
	_check("ArchiveLectern is instantiated under ArchiveStele", lectern != null)
	if lectern == null:
		MetaProgression._restore(prev_meta)
		return

	var legacy_absent := true
	for realm in 4:
		if stele.get_node_or_null("Pillar%d" % realm) != null:
			legacy_absent = false
	_check("Legacy Pillar0..Pillar3 are removed", legacy_absent)

	var tome := lectern.get_open_tome_node()
	_check("OpenAstralTome exists with curved pages, covers, turning leaf, and astral chart",
		tome != null
		and tome.get_node_or_null("LeftCover") != null
		and tome.get_node_or_null("RightCover") != null
		and tome.get_node_or_null("LeftPageSurface") != null
		and tome.get_node_or_null("RightPageSurface") != null
		and tome.get_node_or_null("TurningPage") != null
		and tome.get_node_or_null("DiaryScriptLines") != null
		and tome.find_child("AstralChart", true, false) != null)

	var plaque := lectern.find_child("ArchivePlaque", true, false) as Node3D
	var title := lectern.find_child("ArchiveTitle", true, false) as Label3D
	_check("Archive nameplate is elevated off the floor and titled 星象档案",
		plaque != null and plaque.position.y >= 0.55
		and title != null and title.text == "星象档案")

	var collider := lectern.get_node_or_null("LecternCollider") as StaticBody3D
	var shape_node := collider.get_child(0) as CollisionShape3D if collider != null and collider.get_child_count() > 0 else null
	_check("Jolt StaticBody3D collider is configured on CollisionLayers.WORLD with BoxShape3D",
		collider != null
		and collider.collision_layer == CollisionLayers.WORLD
		and collider.collision_mask == CollisionLayers.NONE
		and shape_node != null
		and shape_node.shape is BoxShape3D
		and collider.position.y > 0.3)

	var bounds := lectern.measure_visual_bounds()
	_check("Lectern total height stays compact (<= 1.50m) instead of 2.86m pillars",
		bounds.size.y > 0.95 and bounds.end.y <= 1.50 and bounds.size.x <= 1.80)

	# Physics sightline check: viewing KeepsakeCabinet from the hall aisle passes cleanly over the lectern.
	var space := hub.get_world_3d().direct_space_state
	var eye_from := Vector3(1.8, 1.55, 2.0)
	var cabinet_target := Vector3(5.1, 1.85, -6.0)
	var ray := PhysicsRayQueryParameters3D.create(eye_from, cabinet_target, CollisionLayers.WORLD)
	var hit := space.intersect_ray(ray)
	var blocked_by_lectern: bool = (not hit.is_empty()) and (hit.get("collider") == collider)
	_check("Sightline from hall aisle to KeepsakeCabinet is unobstructed by ArchiveLectern", not blocked_by_lectern)

	# Progression state mapping across all four bound realm volumes
	for realm in 4:
		var vol := lectern.get_volume_node(realm)
		_check("Volume%d exists with Cover, PageBlock, RealmGem, BookmarkFinial, Kintsugi" % realm,
			vol != null
			and vol.get_node_or_null("Cover") != null
			and vol.get_node_or_null("PageBlock") != null
			and vol.get_node_or_null("RealmGem") != null
			and vol.get_node_or_null("BookmarkFinial") != null
			and vol.get_node_or_null("Kintsugi") != null)
		var cover := vol.get_node("Cover") as MeshInstance3D
		var gem := vol.get_node("RealmGem") as MeshInstance3D
		var bm := vol.get_node("BookmarkFinial") as MeshInstance3D
		var kintsugi := vol.get_node("Kintsugi") as Node3D
		var cover_mat := cover.material_override as StandardMaterial3D
		var gem_mat := gem.material_override as StandardMaterial3D
		var bm_mat := bm.material_override as StandardMaterial3D
		var accent := EditorialStyle.realm_accent(realm)

		_check("Volume%d starts dormant before visiting" % realm,
			cover_mat.albedo_color.is_equal_approx(ArchiveLectern.LEATHER_DORMANT)
			and not gem_mat.emission_enabled
			and not bm_mat.emission_enabled
			and not kintsugi.visible)

		MetaProgression.record_archive(realm)
		await _frames(1)
		_check("Volume%d illuminates crystal gem and bookmark when visited" % realm,
			cover_mat.albedo_color.is_equal_approx(ArchiveLectern.LEATHER_DORMANT)
			and gem_mat.emission_enabled and gem_mat.emission.is_equal_approx(accent)
			and bm_mat.emission_enabled and not kintsugi.visible)

		MetaProgression.record_archive(realm, true)
		await _frames(1)
		_check("Volume%d intensifies crystal and tints dark leather when defeated" % realm,
			cover_mat.albedo_color.is_equal_approx(ArchiveLectern.LEATHER_DORMANT.lerp(accent, 0.24))
			and gem_mat.emission_energy_multiplier >= 1.0
			and cover_mat.roughness >= 0.40)

	MetaProgression.record_archive(-1, false, true)
	await _frames(1)
	var lectern_kintsugi := lectern.find_child("LecternKintsugi", true, false) as Node3D
	var all_vol_kintsugi := true
	for realm in 4:
		var vol := lectern.get_volume_node(realm)
		if not (vol.get_node("Kintsugi") as Node3D).visible:
			all_vol_kintsugi = false
	_check("Reconciliation illuminates kintsugi seams on all 4 volumes and pedestal",
		all_vol_kintsugi and lectern_kintsugi != null and lectern_kintsugi.visible)

	# Motion update sanity check
	var focus := lectern.find_child("AstralFocus", true, false) as Node3D
	var focus_y0 := focus.position.y if focus != null else 0.0
	lectern.update_motion(1.0)
	_check("update_motion gently animates AstralFocus without error",
		focus != null and not is_equal_approx(focus.position.y, focus_y0))

	# Interaction prompt + StasisArchiveModal open/close
	hub.player.position = Vector3(4.2, 0.02, 0.65)
	hub.player.rotation.y = 0.0
	hub.player.reset_physics_interpolation()
	await _physics_frames(3)
	_check("Approaching ArchiveLectern displays archive interaction prompt",
		hub._prompt.visible and hub._prompt_label.text == "[ F ] 心象档案与赐福图鉴")

	var press := InputEventAction.new()
	press.action = &"interact"
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(2)
	var archive := hub.get_node("HubInterface/StasisArchiveModal") as StasisArchiveModal
	_check("Interact opens StasisArchiveModal and pauses tree",
		archive != null and archive.visible and get_tree().paused)

	archive.close()
	await _frames(2)
	_check("Closing StasisArchiveModal unpauses hub cleanly",
		not archive.visible and not get_tree().paused)

	hub.queue_free()
	await _frames(2)
	MetaProgression._restore(prev_meta)
	if _failed == 0:
		print("ALL PASSED")
