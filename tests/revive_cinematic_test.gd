extends Node
## Talent/keepsake revival cinematics:
## a lethal hit converted by Health.lethal_guard must replay the death shatter,
## then immediately reassemble the body and return control (no instant HP refill),
## while a subsequent unguarded lethal hit still follows the normal death path.

const STAGE_SCENE := preload("res://maps/realms/sloth_1.tscn")

var _checks := 0
var _failures := 0
var _elapsed := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	await _test_talent_revive_cinematic()
	print("REVIVE CINEMATIC SUMMARY: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > 90.0:
		push_error("Revive cinematic test timed out")
		get_tree().quit(1)


func _test_talent_revive_cinematic() -> void:
	var store := MetaProgressionStore.new()
	store.override_path = "user://revive_cine_test_%d.json" % OS.get_process_id()
	add_child(store)
	store.reset_profile()
	store.will_shards = 1000
	store.reality_anchors = 10
	store.purchase_mirror("defiance")
	store.set_mirror_side("r3", "A")
	store.begin_run("revive-cine-defiance")

	var stage := STAGE_SCENE.instantiate() as RealmStage
	stage.campaign = true
	add_child(stage)
	await _physics(4)
	var player := stage.player
	store.apply_to_player(player)
	player.health.invulnerable = false
	player.health.dash_invulnerable = false
	player.health.revival_invulnerable = false
	player.health._revival_invulnerable_left = 0.0
	player.health.hurt_invulnerable = false
	player.health._hurt_grace_left = 0.0
	player.health.health = player.health.max_health
	var max_hp := player.health.max_health
	var expected_hp := max_hp * 0.5

	_check("stage mounts campaign HUD and pause menu unpaused",
		stage.campaign and is_instance_valid(stage.hud)
		and is_instance_valid(stage.hud.pause_menu) and not get_tree().paused
		and not stage.is_reviving())

	# Lethal hit intercepted by Defiance: HP is restored, but control must NOT resume.
	# Stand in for a death mid-run: the shatter freezes the body's leg blend at full.
	var body := player.get_node("ShadowBody") as ProtagonistBody
	body._run_blend = 1.0
	body._tree.set("parameters/legs/blend_amount", 1.0)
	player.velocity = Vector3(0.0, 0.0, -5.0)
	player.health.apply_damage(9999.0, Hitbox.BodyPart.BODY, null,
		{"bypass_osp": true, "ignore_hurt_grace": true})
	await _physics(2)

	_check("lethal hit is converted by Defiance (HP restored, alive, stage not fallen)",
		not player.health.is_dead() and is_equal_approx(player.health.health, expected_hp)
		and not stage.fallen and not is_instance_valid(stage.death_shatter))
	var sequence := stage.revive_sequence
	_check("revival starts the death shatter instead of instant resume",
		stage.is_reviving() and is_instance_valid(sequence)
		and is_instance_valid(sequence.shatter) and sequence.shatter.is_active()
		and sequence.shatter.phase in [PlayerDeathShatter.Phase.PULLBACK, PlayerDeathShatter.Phase.SHATTER]
		and player.cinematic_locked)
	_check("death presentation owns the camera with third-person body visible",
		is_instance_valid(sequence.shatter.camera)
		and player.get_viewport().get_camera_3d() == sequence.shatter.camera
		and (player.get_node("ShadowBody") as ProtagonistBody).visible
		and not player.melee.visible)
	_check("HUD hidden and pause blocked during revive cinematic",
		not stage.hud.visible and stage.hud.pause_menu.input_blocked)
	_check("revival shatter suppresses the fade-to-black cut",
		is_instance_valid(sequence.shatter._fade_rect) and not sequence.shatter._fade_rect.visible)
	_check("revival keeps the body's animation processing alive through the shatter",
		body.is_processing())
	_check("revival invulnerability spans the cinematic plus post-revive grace",
		player.health.revival_invulnerable
		and player.health.revival_invulnerable_remaining() >= PlayerReviveSequence.TOTAL_DURATION - 0.25)

	# Shatter must finish, then the reassembly ritual starts immediately.
	var last_shatter_cam := Vector3.INF
	var last_shatter_basis := Basis.IDENTITY
	var last_shatter_fov := 0.0
	var last_shatter_pieces: Array[Transform3D] = []
	var reached_reassembly := false
	for _i in 240:
		if is_instance_valid(sequence) and is_instance_valid(sequence.reassembly):
			reached_reassembly = true
			break
		if is_instance_valid(sequence) and is_instance_valid(sequence.shatter):
			if is_instance_valid(sequence.shatter.camera):
				last_shatter_cam = sequence.shatter.camera.global_transform.origin
				last_shatter_basis = sequence.shatter.camera.global_transform.basis
				last_shatter_fov = sequence.shatter.camera.fov
			if sequence.shatter.pieces.size() == 56:
				last_shatter_pieces.clear()
				for piece in sequence.shatter.pieces:
					if is_instance_valid(piece):
						last_shatter_pieces.append(piece.global_transform)
		await get_tree().physics_frame
	_check("death shatter completes and transitions straight into reassembly",
		reached_reassembly and is_instance_valid(sequence)
		and not is_instance_valid(sequence.shatter)
		and sequence.reassembly.is_active()
		and is_instance_valid(sequence.reassembly.camera)
		and player.get_viewport().get_camera_3d() == sequence.reassembly.camera
		and player.cinematic_locked and not stage.hud.visible
		and stage.hud.pause_menu.input_blocked
		and is_zero_approx(body._run_blend))
	var handoff_angle := 180.0
	if reached_reassembly:
		handoff_angle = rad_to_deg(sequence.reassembly._camera_start_basis.get_rotation_quaternion().angle_to(
			last_shatter_basis.get_rotation_quaternion()))
	_check("reassembly camera continues the death shatter's final framing (position, aim and fov)",
		reached_reassembly and sequence.reassembly._camera_override
		and sequence.reassembly._camera_has_start_basis
		and last_shatter_cam.is_finite()
		and sequence.reassembly._cam_start_pos.distance_to(last_shatter_cam) < 0.05
		and handoff_angle < 0.5
		and is_equal_approx(sequence.reassembly._cam_start_fov, last_shatter_fov))
	var scatter_max_y := -INF
	var scatter_max_r := 0.0
	var floor_continuity := 0.0
	if reached_reassembly:
		for piece in sequence.reassembly.pieces:
			scatter_max_y = maxf(scatter_max_y, piece.global_position.y)
		for idx in sequence.reassembly.pieces.size():
			var gpos: Vector3 = sequence.reassembly._origins[idx].origin
			scatter_max_r = maxf(scatter_max_r, Vector2(gpos.x - player.global_position.x, gpos.z - player.global_position.z).length())
			if idx < last_shatter_pieces.size():
				floor_continuity = maxf(floor_continuity, gpos.distance_to(last_shatter_pieces[idx].origin))
	_check("ground revival gathers the shards up from the floor (not floating mid-air)",
		reached_reassembly and sequence.reassembly._grounded
		and sequence.reassembly.pieces.size() == 56
		and not sequence.reassembly._ground_rest_transforms.is_empty()
		and scatter_max_y < player.global_position.y + 0.75)
	_check("reassembly starts from the death shatter's actual debris field (no repositioned shards)",
		reached_reassembly and sequence.reassembly._ground_rest_transforms.size() == 56
		and floor_continuity < 0.25 and scatter_max_r > 1.2)

	var restored := await _wait_until(func() -> bool:
		return not stage.is_reviving(), 300)
	await _physics(2)
	_check("revive cinematic finishes and returns first-person control/HUD",
		restored and not player.cinematic_locked
		and player.get_viewport().get_camera_3d() == player.view_camera
		and player.weapon.visible == player.is_weapon_held()
		and player.melee.visible and player.melee.is_processing()
		and stage.hud.visible and not stage.hud.pause_menu.input_blocked
		and not get_tree().paused
		and not stage.fallen and not is_instance_valid(stage.death_shatter))
	_check("restored HP stays at Defiance 50% with the 1s post-revive invulnerability remaining",
		not player.health.is_dead() and is_equal_approx(player.health.health, expected_hp)
		and player.health.revival_invulnerable
		and player.health.revival_invulnerable_remaining() > 0.8)
	_check("mid-run legs settle to idle during reassembly and stay live after revive",
		body.is_processing() and is_zero_approx(body._run_blend)
		and is_zero_approx(float(body._tree.get("parameters/legs/blend_amount"))))
	_check("revive sequence leaves no leftover presentation nodes",
		stage.find_children("PlayerReviveSequence", "", true, false).is_empty()
		and stage.find_children("ReviveFadeOverlay", "", true, false).is_empty())

	# The single Defiance charge is spent: an unguarded lethal hit is a real death.
	player.health.revival_invulnerable = false
	player.health._revival_invulnerable_left = 0.0
	player.health.hurt_invulnerable = false
	player.health._hurt_grace_left = 0.0
	player.health.apply_damage(9999.0, Hitbox.BodyPart.BODY, null,
		{"bypass_osp": true, "ignore_hurt_grace": true})
	await _physics(2)
	_check("next unguarded lethal hit still follows the normal death shatter path",
		stage.fallen and player.health.is_dead()
		and not stage.is_reviving()
		and is_instance_valid(stage.death_shatter) and stage.death_shatter.is_active())

	stage.queue_free()
	await get_tree().process_frame
	var path := store.override_path
	store.queue_free()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))


func _wait_until(predicate: Callable, max_frames: int) -> bool:
	for _i in max_frames:
		if predicate.call():
			return true
		await get_tree().physics_frame
	return predicate.call()


func _physics(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
	print(("[PASS] " if passed else "[FAIL] ") + label)
