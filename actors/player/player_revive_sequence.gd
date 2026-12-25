class_name PlayerReviveSequence
extends Node
## In-combat revival presentation (Defiance / Stubborn Ember / Anchor Watch / Rift):
## replays the lethal-hit PlayerDeathShatter pullback + 56-shard crystal shatter,
## then cuts straight into the HubBodyReassembly ritual (no black fade in
## between) and returns to first-person control. Presentation only; Health and
## RealmStage own HP, invulnerability, HUD and input gating.

signal completed

## Invulnerability window kept after control returns (seconds).
const POST_REVIVE_GRACE := 1.0
## Nominal lengths of the reused presentations:
## PlayerDeathShatter: PULLBACK 0.38 + SHATTER 1.05 + AFTERMATH 0.42
## Abyss PlayerDeathShatter: ABYSS_PULLBACK 0.54 + ABYSS_SHATTER 1.10 + ABYSS_AFTERMATH 0.46
## HubBodyReassembly: SCATTERED 0.25 + CONVERGE 1.15 + SOLIDIFY 0.30 + CAMERA_RETURN 0.65
const SHATTER_TOTAL := 0.38 + 1.05 + 0.42
const ABYSS_SHATTER_TOTAL := 0.54 + 1.10 + 0.46
const REASSEMBLY_TOTAL := 0.25 + 1.15 + 0.30 + 0.65
const TOTAL_DURATION := SHATTER_TOTAL + REASSEMBLY_TOTAL
const ABYSS_TOTAL_DURATION := ABYSS_SHATTER_TOTAL + REASSEMBLY_TOTAL

var shatter: PlayerDeathShatter
var reassembly: HubBodyReassembly

var _player: Player
var _cause: StringName = &"combat"
var _abyss_boundary: RealmVoid
var _body_rest_xf := Transform3D.IDENTITY
var _has_body_rest := false
var _completed := false


static func total_duration(cause: StringName = &"combat") -> float:
	return ABYSS_TOTAL_DURATION if cause == &"abyss" else TOTAL_DURATION


func _init() -> void:
	name = "PlayerReviveSequence"
	process_mode = Node.PROCESS_MODE_ALWAYS


func is_active() -> bool:
	return is_instance_valid(shatter) or is_instance_valid(reassembly)


func begin(target_player: Player, cause: StringName = &"combat", abyss_boundary: RealmVoid = null) -> bool:
	if _completed or is_active():
		return false
	if not is_instance_valid(target_player) or not target_player.is_inside_tree():
		return false
	_player = target_player
	_cause = cause
	_abyss_boundary = abyss_boundary
	_has_body_rest = false
	if _cause == &"abyss":
		# The abyss plunge tumbles the shadow body; remember its upright rest
		# transform so the reassembly samples an upright pose, not a fallen one.
		var body := _player.get_node_or_null("ShadowBody") as ProtagonistBody
		if is_instance_valid(body):
			_body_rest_xf = body.transform
			_has_body_rest = true
	shatter = PlayerDeathShatter.new()
	add_child(shatter)
	shatter.completed.connect(_on_shatter_completed, CONNECT_ONE_SHOT)
	if not shatter.begin(_player, _cause):
		shatter.queue_free()
		shatter = null
		return false
	# Revival must not pass through the death flow's fade-to-black: the shatter
	# cuts straight into the reassembly. Also keep the speed-driven leg blend
	# alive so dying mid-run settles to the resting stance instead of freezing
	# the run cycle that PlayerDeathShatter would otherwise leave paused.
	if is_instance_valid(shatter._fade_rect):
		shatter._fade_rect.visible = false
	var body := _player.get_node_or_null("ShadowBody") as ProtagonistBody
	if is_instance_valid(body):
		body.set_process(true)
	return true


func cancel() -> void:
	_release_abyss_boundary()
	## Remove synchronously so children's _exit_tree restores camera / hitstop /
	## player state before the caller starts another presentation (e.g. real death).
	if is_inside_tree():
		var parent := get_parent()
		if parent != null:
			parent.remove_child(self)
	queue_free()


func _release_abyss_boundary() -> void:
	if is_instance_valid(_abyss_boundary):
		_abyss_boundary.cancel_revive_hold()
	_abyss_boundary = null


func _exit_tree() -> void:
	_release_abyss_boundary()


func _on_shatter_completed() -> void:
	if _completed:
		return
	var framing_xf := Transform3D.IDENTITY
	var framing_fov := 0.0
	var has_framing := false
	var ground_rest: Array[Transform3D] = []
	if _cause != &"abyss" and is_instance_valid(shatter):
		if is_instance_valid(shatter.camera) and shatter.camera.is_inside_tree():
			framing_xf = shatter.camera.global_transform
			framing_fov = shatter.camera.fov
			has_framing = true
		# Capture where each fragment's rigid body came to rest so the grounded
		# reassembly starts from the exact debris field the player just saw.
		for piece in shatter.pieces:
			if is_instance_valid(piece):
				var piece_xf: Transform3D = piece.global_transform
				ground_rest.append(Transform3D(piece_xf.basis.orthonormalized(), piece_xf.origin))
	if is_instance_valid(shatter):
		shatter.queue_free()
		shatter = null
	if not is_instance_valid(_player) or not _player.is_inside_tree():
		_release_abyss_boundary()
		_finish()
		return
	if _cause == &"abyss":
		# The abyss plunge shatter played in the void; restore the body's rest
		# transform (clearing the plunge tumble) and hand the player back to
		# solid ground before the reassembly takes over the camera there.
		var body := _player.get_node_or_null("ShadowBody") as ProtagonistBody
		if is_instance_valid(body) and _has_body_rest:
			body.transform = _body_rest_xf
		if is_instance_valid(_abyss_boundary):
			_abyss_boundary.return_revived_player(_player)
		_abyss_boundary = null
	reassembly = HubBodyReassembly.new()
	add_child(reassembly)
	reassembly.completed.connect(_on_reassembly_completed, CONNECT_ONE_SHOT)
	if _cause != &"abyss":
		# Floor death: gather the shards up off the ground from the exact spots
		# the death shatter's debris came to rest, reversing the burst.
		reassembly.set_grounded_assembly(true)
		if not ground_rest.is_empty():
			reassembly.set_ground_rest_transforms(ground_rest)
	if has_framing:
		# Hand over the shatter's exact final camera pose and fov (position and
		# aim) so the cut is frame-identical and the aim eases onto the body
		# during convergence.
		var focus := _player.global_position + Vector3(0.0, 1.02, 0.0)
		var to_cam := framing_xf.origin - focus
		var converge := framing_xf.origin
		if to_cam.length() > 2.2:
			converge = focus + to_cam.normalized() * maxf(to_cam.length() - 0.70, 1.9)
		converge.y = maxf(converge.y, focus.y + 0.45)
		reassembly.set_camera_handoff(framing_xf, converge, framing_fov)
	if not reassembly.begin(_player):
		reassembly.queue_free()
		reassembly = null
		_restore_player_fallback()
		_finish()
		return


func _on_reassembly_completed() -> void:
	if _completed:
		return
	if is_instance_valid(reassembly):
		reassembly.queue_free()
		reassembly = null
	_finish()


func _finish() -> void:
	if _completed:
		return
	_completed = true
	completed.emit()


## Mirrors HubBodyReassembly._restore_player_state when the rebuild cannot start.
func _restore_player_fallback() -> void:
	if not is_instance_valid(_player):
		return
	var body := _player.get_node_or_null("ShadowBody") as ProtagonistBody
	if is_instance_valid(body):
		if _player.get_meta("kintsugi_complete", false):
			BodyReassembly.apply_kintsugi(_player)
		body.settle_to_idle()
		body.set_third_person_visible(false)
		body.show()
	var keep_crown_hidden := bool(_player.get_meta("kintsugi_complete", false))
	var crown := _player.get_node_or_null("CrownVoiceSystem")
	if is_instance_valid(crown) and crown.has_method("set_cinematic_hidden"):
		crown.call("set_cinematic_hidden", keep_crown_hidden)
	if is_instance_valid(_player.view_camera):
		_player.view_camera.fov = _player.base_fov
		_player.view_camera.transform = Transform3D.IDENTITY
		_player.view_camera.make_current()
	if _player.is_weapon_held() and is_instance_valid(_player.weapon):
		_player.weapon.show()
	if _player.combat_enabled and is_instance_valid(_player.melee):
		_player.melee.show()
	_player.set_cinematic_locked(false)
