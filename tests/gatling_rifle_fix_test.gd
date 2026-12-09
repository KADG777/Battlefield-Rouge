extends Node3D
## Automated verification for Gatling pose/scale/barrel-spin and Rifle compact scale/ADS clearance.
## Runs in both Linux native Godot and Windows Godot --headless.

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const WEAPON_VIEW_PATHS := {
	"obsidian_pistol": "res://weapons/obsidian_pistol/obsidian_pistol_view.tscn",
	"rifle": "res://weapons/rifle/rifle_view.tscn",
	"laser": "res://weapons/laser/laser_view.tscn",
	"shotgun": "res://weapons/shotgun/shotgun_view.tscn",
	"gatling": "res://weapons/gatling/gatling_view.tscn",
}

var _checks := 0
var _failures := 0


func _check(label: String, passed: bool, detail := "") -> void:
	_checks += 1
	if not passed:
		_failures += 1
		print("FAIL %s%s" % [label, "" if detail.is_empty() else " (%s)" % detail])
	else:
		print("PASS %s%s" % [label, "" if detail.is_empty() else " (%s)" % detail])


func _compute_view_aabb(view: Node3D) -> AABB:
	var has_box := false
	var acc := AABB()
	var inv_root := view.global_transform.affine_inverse()
	for node in view.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null:
			continue
		var rel := inv_root * mi.global_transform
		var box := mi.mesh.get_aabb()
		for i in range(8):
			var pt := rel * box.get_endpoint(i)
			if not has_box:
				acc = AABB(pt, Vector3.ZERO)
				has_box = true
			else:
				acc = acc.expand(pt)
	return acc


func _ready() -> void:
	seed(20261208)
	_run.call_deferred()


func _run() -> void:
	# === 1. Five-weapon scale calibration ===
	var boxes: Dictionary = {}
	var vols: Dictionary = {}
	for wid: String in WEAPON_VIEW_PATHS.keys():
		var packed := load(str(WEAPON_VIEW_PATHS[wid])) as PackedScene
		var inst := packed.instantiate() as Node3D
		add_child(inst)
		var box := _compute_view_aabb(inst)
		boxes[wid] = box
		vols[wid] = box.size.x * box.size.y * box.size.z
		inst.queue_free()
	await get_tree().process_frame

	var gat_box: AABB = boxes["gatling"]
	var rif_box: AABB = boxes["rifle"]
	var gat_is_largest := true
	for wid: String in WEAPON_VIEW_PATHS.keys():
		if wid == "gatling":
			continue
		var other: AABB = boxes[wid]
		if gat_box.size.x <= other.size.x or gat_box.size.y <= other.size.y \
				or gat_box.size.z <= other.size.z or float(vols["gatling"]) <= float(vols[wid]):
			gat_is_largest = false
	_check(
		"gatling is strictly largest weapon in W, H, L, and bounding volume",
		gat_is_largest,
		"gatling=%.0fx%.0fx%.0fmm" % [gat_box.size.x * 1000.0, gat_box.size.y * 1000.0, gat_box.size.z * 1000.0]
	)
	_check(
		"rifle scaled down to compact assault rifle bounds (<65mm W, <220mm H, <600mm L)",
		rif_box.size.x < 0.065 and rif_box.size.y < 0.220 and rif_box.size.z < 0.600
			and rif_box.size.z > (boxes["obsidian_pistol"] as AABB).size.z * 2.0,
		"rifle=%.0fx%.0fx%.0fmm" % [rif_box.size.x * 1000.0, rif_box.size.y * 1000.0, rif_box.size.z * 1000.0]
	)
	_check(
		"rifle upper receiver max_y is flattened below +95mm above grip",
		rif_box.end.y < 0.095,
		"rifle_max_y=%.1fmm" % (rif_box.end.y * 1000.0)
	)

	# === 2. Gatling low-slung carry pose & dual-anchor IK ===
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.weapon.set_process(false)
	player.melee.set_process(false)
	var body := player.get_node("ShadowBody") as ProtagonistBody
	var skeleton := body._skeleton as Skeleton3D
	await get_tree().process_frame

	player.equip_weapon("gatling", 1)
	player.weapon.set_process(false)
	player.weapon._view_base = player.weapon.data.hip_position
	player.weapon._view.position = player.weapon.data.hip_position
	player._pitch = 0.0
	player._apply_look()
	body.pose_arms()
	await get_tree().process_frame
	body.pose_arms()

	var gat_lg := body.active_left_grip()
	var gat_rg := body.active_right_grip()
	var cluster := player.weapon.get_barrel_cluster()
	_check("gatling activates LeftGrip (top carry handle) and RightGrip (rear low-slung grip)",
		gat_lg != null and gat_rg != null and gat_lg.position.y > 0.04)
	_check("gatling BarrelCluster exists, is slung below grips, and holds rotating barrel meshes",
		cluster != null and cluster.position.y < -0.02 and cluster.find_children("*", "MeshInstance3D", true, false).size() >= 6,
		"cluster_y=%.3f, meshes=%d" % [
			cluster.position.y if cluster != null else 0.0,
			cluster.find_children("*", "MeshInstance3D", true, false).size() if cluster != null else 0,
		])
	_check("gatling hip_position is slung lower than rifle hip_position",
		player.weapon.data.hip_position.y < (load("res://weapons/rifle/rifle.tres") as WeaponData).hip_position.y - 0.08)

	var l_anchor := Transform3D(gat_lg.global_basis.orthonormalized(), gat_lg.global_position)
	var r_anchor := Transform3D(gat_rg.global_basis.orthonormalized(), gat_rg.global_position)
	var l_hand := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand")).origin)
	var r_hand := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("RightHand")).origin)
	var l_err_mm := l_hand.distance_to(l_anchor * ProtagonistBody.LEFT_PISTOL_WRIST) * 1000.0
	var r_err_mm := r_hand.distance_to(r_anchor * ProtagonistBody.RIGHT_PISTOL_WRIST) * 1000.0
	_check("gatling left & right wrist IK converge cleanly (< 8mm)",
		l_err_mm < 8.0 and r_err_mm < 8.0,
		"L=%.2fmm R=%.2fmm" % [l_err_mm, r_err_mm])

	# === 3. Gatling barrel rotation across idle -> spin_up -> firing -> spin_down ===
	_check("gatling idle barrel spin speed and angle start at 0",
		is_zero_approx(player.weapon.get_barrel_spin_speed())
		and is_zero_approx(player.weapon.get_barrel_spin_angle()))

	player.weapon.set_trigger_held(true)
	player.weapon._process(0.15)
	var speed_up_1 := player.weapon.get_barrel_spin_speed()
	var angle_up_1 := player.weapon.get_barrel_spin_angle()
	var rot_up_1 := cluster.rotation.z
	player.weapon._process(0.15)
	var speed_up_2 := player.weapon.get_barrel_spin_speed()
	var angle_up_2 := player.weapon.get_barrel_spin_angle()
	_check("gatling barrel accelerates and rotates during spin_up",
		speed_up_1 > 0.0 and speed_up_2 > speed_up_1 and angle_up_2 > angle_up_1 and rot_up_1 > 0.0,
		"w1=%.2f w2=%.2f rad/s" % [speed_up_1, speed_up_2])

	# Finish spin-up into full firing rotation
	for _i in range(25):
		player.weapon._process(0.04)
	var speed_fire := player.weapon.get_barrel_spin_speed()
	var angle_fire_a := player.weapon.get_barrel_spin_angle()
	var rot_fire_a := cluster.rotation.z
	player.weapon._process(0.05)
	var angle_fire_b := player.weapon.get_barrel_spin_angle()
	var rot_fire_b := cluster.rotation.z
	_check("gatling reaches full barrel spin speed while firing and advances cluster rotation",
		player.weapon.is_spun_up()
		and is_equal_approx(speed_fire, Weapon.MAX_BARREL_SPIN_RAD_S)
		and angle_fire_b > angle_fire_a + 0.8
		and not is_equal_approx(rot_fire_a, rot_fire_b),
		"w_fire=%.2f d_angle=%.2f rad" % [speed_fire, angle_fire_b - angle_fire_a])

	# Release trigger: spin_down decays speed smoothly while coasting forward, then stops at 0
	player.weapon.set_trigger_held(false)
	player.weapon._process(0.15)
	var speed_down_1 := player.weapon.get_barrel_spin_speed()
	var angle_down_1 := player.weapon.get_barrel_spin_angle()
	_check("gatling barrel decelerates and coasts during spin_down",
		speed_down_1 > 0.0 and speed_down_1 < speed_fire and angle_down_1 > angle_fire_b,
		"w_down=%.2f rad/s" % speed_down_1)

	for _i in range(30):
		player.weapon._process(0.05)
	var angle_stopped_a := player.weapon.get_barrel_spin_angle()
	player.weapon._process(0.05)
	var angle_stopped_b := player.weapon.get_barrel_spin_angle()
	_check("gatling barrel stops completely once spin_down finishes",
		is_zero_approx(player.weapon.get_spin_progress())
		and is_zero_approx(player.weapon.get_barrel_spin_speed())
		and is_equal_approx(angle_stopped_a, angle_stopped_b))

	# === 4. Rifle ADS zero crosshair occlusion ===
	player.equip_weapon("rifle", 1)
	player.weapon.set_process(false)
	player.weapon.aiming = true
	player.weapon._view_base = player.weapon.data.ads_position
	player.weapon._view.position = player.weapon.data.ads_position
	player.view_camera.fov = player.weapon.data.ads_fov
	player._pitch = 0.0
	player._apply_look()
	body.pose_arms()
	await get_tree().process_frame
	body.pose_arms()

	var inv_cam := player.view_camera.global_transform.affine_inverse()
	var max_y_cam := -999.0
	for node in player.weapon._view.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null:
			continue
		var xf := inv_cam * mi.global_transform
		var box := mi.mesh.get_aabb()
		for i in range(8):
			var pt := xf * box.get_endpoint(i)
			max_y_cam = maxf(max_y_cam, pt.y)
	_check("rifle ADS keeps all weapon geometry strictly below center crosshair (max_y < -15mm)",
		max_y_cam < -0.015,
		"max_y_in_cam=%.1fmm" % (max_y_cam * 1000.0))

	var rif_lg := body.active_left_grip()
	var rif_rg := body.active_right_grip()
	_check("rifle keeps LeftGrip active and RightGrip null (standard pistol-grip fallback)",
		rif_lg != null and rif_rg == null)

	# === 5. Aspect accents & thermostat gauge stay flush on updated Gatling & Rifle frames ===
	player.equip_weapon("gatling", 1, "gatling_thermostat", 3)
	await get_tree().process_frame
	var gat_view := player.weapon._view as Node3D
	var housing := gat_view.find_child("Rotary_Motor_Housing", true, false) as MeshInstance3D
	var accent := gat_view.get_node_or_null(WeaponAspectVisuals.ACCENT_NODE_NAME) as Node3D
	var gauge := gat_view.get_node_or_null(WeaponAspectVisuals.THERMOSTAT_GAUGE_NAME) as Node3D
	var max_gap_mm := 999.0
	if housing != null and accent != null and gauge != null:
		var inv_view := gat_view.global_transform.affine_inverse()
		var h_xf := inv_view * housing.global_transform
		var h_local_box := housing.mesh.get_aabb()
		var h_box := AABB(h_xf * h_local_box.get_endpoint(0), Vector3.ZERO)
		for k in range(1, 8):
			h_box = h_box.expand(h_xf * h_local_box.get_endpoint(k))
		max_gap_mm = 0.0
		for holder in [accent, gauge]:
			for child in holder.find_children("*", "MeshInstance3D", true, false):
				var mi := child as MeshInstance3D
				if mi == null or mi.mesh == null:
					continue
				var center := (inv_view * mi.global_transform) * mi.mesh.get_aabb().get_center()
				var clamped := center.clamp(h_box.position, h_box.end)
				max_gap_mm = maxf(max_gap_mm, center.distance_to(clamped) * 1000.0)
	_check("gatling_thermostat aspect ridges and gauge sit flush on low-slung motor housing (< 12mm)",
		housing != null and accent != null and gauge != null and max_gap_mm < 12.0,
		"max_gap=%.1fmm" % max_gap_mm)

	player.equip_weapon("rifle", 1, "rifle_metronome", 3)
	player.weapon.set_process(false)
	player.weapon.aiming = true
	player.weapon._view_base = player.weapon.data.ads_position
	player.weapon._view.position = player.weapon.data.ads_position
	player.view_camera.fov = player.weapon.data.ads_fov
	player._pitch = 0.0
	player._apply_look()
	body.pose_arms()
	await get_tree().process_frame
	var inv_cam_aspect := player.view_camera.global_transform.affine_inverse()
	var max_y_cam_aspect := -999.0
	for node in player.weapon._view.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or not mi.visible or mi.mesh == null:
			continue
		var xf := inv_cam_aspect * mi.global_transform
		var box := mi.mesh.get_aabb()
		for i in range(8):
			max_y_cam_aspect = maxf(max_y_cam_aspect, (xf * box.get_endpoint(i)).y)
	_check("rifle with rank-3 aspect accents still clears ADS center crosshair (max_y < -15mm)",
		max_y_cam_aspect < -0.015,
		"max_y_in_cam=%.1fmm" % (max_y_cam_aspect * 1000.0))

	player.queue_free()
	await get_tree().process_frame
	print("GATLING_RIFLE_FIX_TEST: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)
