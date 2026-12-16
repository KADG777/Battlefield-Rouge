extends Node
## Verifies the dual-anchor weapon grip contract (LeftGrip) in ProtagonistBody:
## - Backward-compatible fallback when no LeftGrip exists (e.g. obsidian pistol)
## - Exact position + rotation attachment when LeftGrip exists (direct Marker3D or nested Node3D)
## - Optional grip_tightness / grip_pose / elbow_pole metadata & melee regrip blending
## - Safe view-swap fallback when old view is queued for deletion
## - Real rifle_view.tscn dual-anchor integration

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const RIFLE_VIEW := preload("res://weapons/rifle/rifle_view.tscn")

var _failures := 0


func _ready() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.weapon.set_process(false)
	player.melee.set_process(false)
	var body := player.get_node("ShadowBody") as ProtagonistBody
	var skeleton := body._skeleton as Skeleton3D
	var forearm_l := body.find_child("GEO_m_forearm_L", true, false) as MeshInstance3D
	await get_tree().process_frame

	# 1. Default obsidian pistol: no LeftGrip -> exact legacy fallback.
	_check_catalog_poses(player, body)
	_pose(player, body, 0.0)
	_check("default pistol has no active LeftGrip", body.active_left_grip() == null)
	var pistol_grip := player.weapon.grip_transform()
	_check_left_wrist_matches(
		skeleton, body,
		Transform3D(pistol_grip.basis.orthonormalized(), pistol_grip.origin),
		0.003, 1.0, "default pistol fallback"
	)
	_check("default pistol keeps BladeGrip weight at 0", is_zero_approx(_blade_weight(forearm_l)))

	# 2. Custom view with direct LeftGrip Marker3D (offset + rotation + non-unit scale + metadata).
	var custom_view := Node3D.new()
	custom_view.name = "CustomDualAnchorView"
	var direct_lg := Marker3D.new()
	direct_lg.name = "LeftGrip"
	direct_lg.position = Vector3(-0.015, 0.045, -0.090)
	direct_lg.rotation_degrees = Vector3(8.0, 12.0, 16.0)
	direct_lg.scale = Vector3(1.4, 0.8, 1.2)
	direct_lg.set_meta(&"grip_tightness", 0.42)
	direct_lg.set_meta(&"elbow_pole", Vector3(-0.55, -0.45, 0.10))
	custom_view.add_child(direct_lg)

	# Also add a nested LeftGrip to verify direct child takes priority over nested .glb node.
	var nested_holder := Node3D.new()
	nested_holder.name = "Model"
	var nested_lg := Node3D.new()
	nested_lg.name = "LeftGrip"
	nested_lg.position = Vector3(0.0, 0.25, -0.50)
	nested_holder.add_child(nested_lg)
	custom_view.add_child(nested_holder)

	_swap_view(player, custom_view, Vector3(0.105, -0.155, -0.25))
	await get_tree().process_frame

	_check("direct LeftGrip takes precedence over nested LeftGrip", body.active_left_grip() == direct_lg)
	for pitch in [0.0, -35.0, 35.0]:
		_pose(player, body, pitch)
		var anchor := Transform3D(direct_lg.global_basis.orthonormalized(), direct_lg.global_position)
		_check_left_wrist_matches(
			skeleton, body, anchor, 0.004, 1.0,
			"direct LeftGrip at pitch %.0f" % pitch
		)
	_check(
		"grip_tightness metadata drives BladeGrip blend shape",
		is_equal_approx(_blade_weight(forearm_l), 0.42)
	)

	# 3. Melee swing overrides to BladeGrip=1.0, then recovery smoothly returns to LeftGrip + tightness.
	_pose(player, body, 0.0)
	player.melee.swing_now()
	player.melee._process(0.12)
	body.pose_arms()
	_check("melee swing sets BladeGrip weight to 1.0", is_equal_approx(_blade_weight(forearm_l), 1.0))
	for _i in range(30):
		player.melee._process(0.02)
		body._process(0.02)
	body.pose_arms()
	var after_melee_anchor := Transform3D(direct_lg.global_basis.orthonormalized(), direct_lg.global_position)
	_check_left_wrist_matches(skeleton, body, after_melee_anchor, 0.004, 1.0, "post-melee return to LeftGrip")
	_check(
		"post-melee BladeGrip weight returns to metadata grip_tightness",
		is_equal_approx(_blade_weight(forearm_l), 0.42)
	)

	# 4. Nested-only LeftGrip (Node3D inside Model) + grip_pose string metadata.
	direct_lg.queue_free()
	nested_lg.position = Vector3(-0.010, 0.030, -0.075)
	nested_lg.rotation_degrees = Vector3(-5.0, 10.0, 6.0)
	nested_lg.set_meta(&"grip_pose", "tight")
	_pose(player, body, 0.0)
	_check("removing direct LeftGrip falls back to nested Model/LeftGrip", body.active_left_grip() == nested_lg)
	var nested_anchor := Transform3D(nested_lg.global_basis.orthonormalized(), nested_lg.global_position)
	_check_left_wrist_matches(skeleton, body, nested_anchor, 0.004, 1.0, "nested Model/LeftGrip")
	_check(
		"grip_pose='tight' maps to 0.65 BladeGrip weight",
		is_equal_approx(_blade_weight(forearm_l), 0.65)
	)

	# 5a. Queue-freeing a view with nested LeftGrip before any replacement view is added
	# must immediately drop the dying nested anchor instead of scanning into the dying subtree.
	custom_view.queue_free()
	_pose(player, body, 0.0)
	_check("dying view with nested LeftGrip yields null active_left_grip", body.active_left_grip() == null)
	_check("dying view resets BladeGrip weight to 0", is_zero_approx(_blade_weight(forearm_l)))

	# 5b. Same-frame view swap to a view without LeftGrip: old view queued_for_deletion must be ignored.
	var fallback_view := Node3D.new()
	fallback_view.name = "FallbackSingleAnchorView"
	_swap_view(player, fallback_view, player.weapon.data.hip_position)
	_pose(player, body, 0.0)
	_check("view without LeftGrip clears active_left_grip immediately", body.active_left_grip() == null)
	var fb_grip := player.weapon.grip_transform()
	_check_left_wrist_matches(
		skeleton, body,
		Transform3D(fb_grip.basis.orthonormalized(), fb_grip.origin),
		0.003, 1.0, "same-frame fallback without LeftGrip"
	)
	_check("fallback view resets BladeGrip weight to 0", is_zero_approx(_blade_weight(forearm_l)))

	# 6. Real rifle_view.tscn generated by the Blender pipeline.
	var rifle_view := RIFLE_VIEW.instantiate() as Node3D
	_swap_view(player, rifle_view, Vector3(0.115, -0.155, -0.185))
	await get_tree().process_frame
	var rifle_muzzle := rifle_view.get_node_or_null("Muzzle") as Marker3D
	var rifle_lg := rifle_view.get_node_or_null("LeftGrip") as Marker3D
	_check("rifle_view.tscn contains Muzzle Marker3D", rifle_muzzle != null)
	_check("rifle_view.tscn contains LeftGrip Marker3D", rifle_lg != null)
	if rifle_lg != null:
		_pose(player, body, 0.0)
		_check("rifle_view LeftGrip becomes active_left_grip", body.active_left_grip() == rifle_lg)
		var rifle_anchor := Transform3D(rifle_lg.global_basis.orthonormalized(), rifle_lg.global_position)
		_check_left_wrist_matches(skeleton, body, rifle_anchor, 0.006, 1.0, "rifle_view.tscn hip pose")

	player.queue_free()
	await get_tree().process_frame
	if _failures == 0:
		print("WEAPON LEFT GRIP: ALL PASSED (0 failed)")
		get_tree().quit(0)
	else:
		print("WEAPON LEFT GRIP: FAIL (%d failed)" % _failures)
		get_tree().quit(1)


func _check_catalog_poses(player: Player, body: ProtagonistBody) -> void:
	var w := player.weapon
	var sk := body._skeleton
	# Return to the default pistol last and verify that no fitted keys linger.
	var ids := WeaponCatalog.IDS.duplicate()
	ids.reverse()
	for id in ids:
		player.equip_weapon(id, 1)
		w._view.position = w.data.hip_position
		_pose(player, body, 0)
		var shape := "" if id == "obsidian_pistol" else "Fit" + String(id).capitalize()
		for level in [3, 0]:
			body.fracture.set_fracture_level(level)
			for side in ["L", "R"]:
				var mesh := body.find_child("GEO_m_forearm_" + side, true, false) as MeshInstance3D
				var shard: MeshInstance3D = body.fracture._left_hand_shard if side == "L" else body.fracture._right_hand_shard
				for piece: MeshInstance3D in [mesh, shard]:
					var ok := shape.is_empty() or piece.find_blend_shape_by_name(shape) >= 0
					for i in piece.get_blend_shape_count():
						var key := (piece.mesh as ArrayMesh).get_blend_shape_name(i)
						var expected := 1.0 if key == shape else 0.0
						ok = ok and is_equal_approx(piece.get_blend_shape_value(i), expected)
					_check("%s level %d %s pose on %s" % [id, level, side, piece.name], ok)
		var worst := 0.0
		for pitch in range(-80, 81, 5):
			_pose(player, body, pitch)
			for side in ["Left", "Right"]:
				var left: bool = side == "Left"
				var grip := body.active_left_grip() if left else body.active_right_grip()
				var anchor := grip.global_transform if grip else w.grip_transform()
				var offset := ProtagonistBody.LEFT_PISTOL_WRIST if left else ProtagonistBody.RIGHT_PISTOL_WRIST
				var wrist := sk.get_bone_global_pose(sk.find_bone(side + "Hand")).origin
				worst = maxf(worst, sk.to_global(wrist).distance_to(anchor * offset))
		_check("%s both wrists at 33 pitches (max %.3f mm)" % [id, worst * 1000], worst < 0.001)


func _swap_view(player: Player, new_view: Node3D, local_pos: Vector3) -> void:
	var old_view: Variant = player.weapon.get("_view")
	if old_view is Node and is_instance_valid(old_view):
		(old_view as Node).queue_free()
	player.weapon.add_child(new_view)
	player.weapon.set("_view", new_view)
	new_view.position = local_pos


func _pose(player: Player, body: ProtagonistBody, pitch_deg: float) -> void:
	player._pitch = deg_to_rad(pitch_deg)
	player._apply_look()
	body.pose_arms()


func _blade_weight(forearm_l: MeshInstance3D) -> float:
	var idx := forearm_l.find_blend_shape_by_name(&"BladeGrip")
	return forearm_l.get_blend_shape_value(idx) if idx >= 0 else -1.0


func _check_left_wrist_matches(
	skeleton: Skeleton3D,
	body: ProtagonistBody,
	anchor: Transform3D,
	pos_tol_m: float,
	rot_tol_deg: float,
	label: String,
) -> void:
	var hand_idx := skeleton.find_bone("LeftHand")
	var actual_pose := skeleton.global_transform * skeleton.get_bone_global_pose(hand_idx)
	var expected_pos := anchor * ProtagonistBody.LEFT_PISTOL_WRIST
	var expected_basis := (anchor.basis * body._left_pistol_basis * (body._hand_basis["Left"] as Basis)).orthonormalized()
	var pos_err := actual_pose.origin.distance_to(expected_pos)
	var rot_err_deg := rad_to_deg(actual_pose.basis.orthonormalized().get_rotation_quaternion().angle_to(
		expected_basis.get_rotation_quaternion()
	))
	_check(
		"%s wrist pos (err %.2fmm <= %.2fmm)" % [label, pos_err * 1000.0, pos_tol_m * 1000.0],
		pos_err <= pos_tol_m
	)
	_check(
		"%s wrist rot (err %.2fdeg <= %.2fdeg)" % [label, rot_err_deg, rot_tol_deg],
		rot_err_deg <= rot_tol_deg
	)


func _check(label: String, ok: bool) -> void:
	if ok:
		print("  [ok] %s" % label)
	else:
		print("  [FAIL] %s" % label)
		_failures += 1
