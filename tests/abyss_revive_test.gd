extends Node
## Lethal void-fall revival: an abyss fall that would kill the player must still
## be answered by a revival talent (Defiance / Stubborn Ember / Anchor Watch / Rift).
## The abyss plunge death presentation plays from the falling position first, then
## the revived player is handed back to solid ground for the crystal reassembly.
## The next unguarded fatal fall still follows the abyss death -> death hub route.

const STAGE_SCENE := preload("res://maps/realms/sloth_1.tscn")

var _checks := 0
var _failures := 0
var _elapsed := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	await _test_abyss_fall_revive()
	print("ABYSS REVIVE SUMMARY: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > 90.0:
		push_error("Abyss revive test timed out")
		get_tree().quit(1)


func _test_abyss_fall_revive() -> void:
	var store := MetaProgressionStore.new()
	store.override_path = "user://abyss_revive_test_%d.json" % OS.get_process_id()
	add_child(store)
	store.reset_profile()
	store.will_shards = 1000
	store.reality_anchors = 10
	store.purchase_mirror("defiance")
	store.set_mirror_side("r3", "A")
	store.begin_run("abyss-revive-defiance")

	var stage := STAGE_SCENE.instantiate() as RealmStage
	stage.campaign = true
	add_child(stage)
	await _physics(4)
	var player := stage.player
	store.apply_to_player(player)
	var body := player.get_node("ShadowBody") as ProtagonistBody
	var body_rest_xf := body.transform
	var realm := stage.geometry
	var void_fall := realm.get("void_fall") as RealmVoid
	var counts := {"recovered": 0, "fatal": 0}
	if is_instance_valid(void_fall):
		void_fall.recovered.connect(func() -> void: counts.recovered += 1)
		void_fall.fatal_fall.connect(func(_body: Node3D) -> void: counts.fatal += 1)
	_check("sloth realm installs its fall boundary for the campaign stage",
		is_instance_valid(void_fall) and is_instance_valid(player))

	_clear_immunity(player)
	player.health.health = 20.0
	var max_hp := player.health.max_health
	var expected_hp := max_hp * 0.5

	# Drop the player below the fall height with less HP than the 30-point fall penalty.
	player.velocity = Vector3(0.0, -8.0, 0.0)
	player.global_position = Vector3(0.0, -13.0, 16.0)
	var revived := await _wait_until(func() -> bool:
		return stage.is_reviving() or stage.fallen or player.health.is_dead(), 120)
	var sequence := stage.revive_sequence
	_check("lethal void fall is converted by Defiance instead of killing the player",
		revived and not player.health.is_dead() and not stage.fallen
		and is_equal_approx(player.health.health, expected_hp)
		and counts.recovered == 0 and counts.fatal == 0)
	_check("void-fall revival still plays the abyss plunge shatter from the abyss",
		stage.is_reviving() and is_instance_valid(sequence)
		and is_instance_valid(sequence.shatter) and sequence.shatter.is_active()
		and sequence.shatter.is_abyss_fall()
		and player.global_position.y <= -10.0
		and is_instance_valid(sequence.shatter.camera)
		and player.get_viewport().get_camera_3d() == sequence.shatter.camera)
	_check("revive cinematic hides HUD and holds invulnerability through the abyss shatter",
		is_instance_valid(sequence) and player.cinematic_locked
		and not stage.hud.visible and stage.hud.pause_menu.input_blocked
		and player.health.revival_invulnerable
		and player.health.revival_invulnerable_remaining() >= PlayerReviveSequence.total_duration(&"abyss") - 0.25)

	var reached_reassembly := await _wait_until(func() -> bool:
		return is_instance_valid(sequence) and is_instance_valid(sequence.reassembly), 300)
	_check("after the abyss shatter the revived player is returned to solid ground for reassembly",
		reached_reassembly and is_instance_valid(sequence)
		and not is_instance_valid(sequence.shatter)
		and sequence.reassembly.is_active()
		and is_instance_valid(sequence.reassembly.camera)
		and player.get_viewport().get_camera_3d() == sequence.reassembly.camera
		and player.global_position.y > -1.5 and counts.recovered == 1)
	_check("the plunge tumble is cleared so the body reassembles upright (not lying down)",
		reached_reassembly and body.transform.is_equal_approx(body_rest_xf))
	var abyss_scatter_max_y := -INF
	if reached_reassembly:
		for piece in sequence.reassembly.pieces:
			abyss_scatter_max_y = maxf(abyss_scatter_max_y, piece.global_position.y)
	_check("abyss revive keeps shards materialising in mid-air rather than off the floor",
		reached_reassembly and not sequence.reassembly._grounded
		and abyss_scatter_max_y > player.global_position.y + 0.6)

	var restored := await _wait_until(func() -> bool:
		return not stage.is_reviving(), 300)
	await _physics(2)
	_check("void-fall revive finishes with first-person control and 1s grace remaining",
		restored and not player.cinematic_locked and not stage.fallen
		and player.get_viewport().get_camera_3d() == player.view_camera
		and stage.hud.visible and not stage.hud.pause_menu.input_blocked
		and player.melee.visible and player.melee.is_processing()
		and player.global_position.y > -1.5
		and not player.health.is_dead() and is_equal_approx(player.health.health, expected_hp)
		and body.transform.is_equal_approx(body_rest_xf)
		and player.health.revival_invulnerable
		and player.health.revival_invulnerable_remaining() > 0.8)

	# The single Defiance charge is spent: the next unguarded lethal fall is a real abyss death.
	await _physics(20)
	_clear_immunity(player)
	player.health.health = 20.0
	player.velocity = Vector3(0.0, -8.0, 0.0)
	player.global_position = Vector3(0.0, -13.0, 16.0)
	var died := await _wait_until(func() -> bool:
		return stage.fallen and player.health.is_dead(), 120)
	await _physics(2)
	_check("next unguarded lethal fall follows the abyss death presentation",
		died and stage.fallen and player.health.is_dead()
		and not stage.is_reviving()
		and is_instance_valid(stage.death_shatter) and stage.death_shatter.is_active()
		and stage.death_shatter.is_abyss_fall()
		and counts.fatal == 1 and counts.recovered == 1)

	stage.queue_free()
	await get_tree().process_frame
	var path := store.override_path
	store.queue_free()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))


func _clear_immunity(player: Player) -> void:
	player.health.invulnerable = false
	player.health.dash_invulnerable = false
	player.health.revival_invulnerable = false
	player.health._revival_invulnerable_left = 0.0
	player.health.hurt_invulnerable = false
	player.health._hurt_grace_left = 0.0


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
