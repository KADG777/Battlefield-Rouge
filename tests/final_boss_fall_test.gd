extends Node
## 终局 Boss 关卡（返程回廊 / 完美替身竞技场）与暴怒 Boss 熔炉谷地共用同一套坠落边界：
## - 玩家坠出平台 / 跌进熔岩槽：扣固定 20 点真实生命并回到上次稳定平台；
## - 生命不足且持有复活手段：走深渊坠落碎裂 → 回到平台重组 → 1 秒复活无敌；
## - 没有再复活：走深渊坠落死亡演出（而非普通战斗碎裂），死因记录为 abyss。

const CORRIDOR_SCENE := preload("res://levels/climax/threshold_corridor.tscn")
const WRATH_BOSS_SCENE := preload("res://maps/realms/wrath_boss.tscn")

var _checks := 0
var _failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	MetaProgression.override_path = "user://final_boss_fall_test_%d.json" % OS.get_process_id()
	MetaProgression.load_save()
	MetaProgression.reset_profile()
	await _corridor_fall_penalty()
	await _corridor_held_forward_recovery()
	await _corridor_abyss_revive()
	await _corridor_abyss_death()
	await _duel_hud_revive()
	await _wrath_boss_lava_penalty()
	await _wrath_boss_lava_revive()
	await _wrath_boss_lava_death()
	await _formal_installed_corridor_fall()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(MetaProgression.override_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(MetaProgression.override_path + suffix))
	print("FINAL BOSS FALL: %d checks, %d failed" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL: %s%s" % [label, "" if detail.is_empty() else " (%s)" % detail])
	print(("[PASS] " if ok else "[FAIL] ") + label + ("" if detail.is_empty() else " :: " + detail))


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


func _until(predicate: Callable, max_frames: int) -> bool:
	for _i in max_frames:
		if predicate.call():
			return true
		await get_tree().physics_frame
	return predicate.call()


func _new_corridor() -> Node3D:
	var corridor := CORRIDOR_SCENE.instantiate()
	add_child(corridor)
	await _frames(3)
	return corridor


func _new_wrath_boss() -> RealmStage:
	var stage := WRATH_BOSS_SCENE.instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = 3
	add_child(stage)
	await _frames(4)
	for enemy in stage.enemies:
		if is_instance_valid(enemy):
			enemy.set_physics_process(false)
	for actor in stage.find_children("*", "Enemy", true, false):
		(actor as Enemy).set_physics_process(false)
	return stage


func _free(node: Node) -> void:
	node.queue_free()
	await _frames(3)


func _clear_immunity(player: Player) -> void:
	player.health.invulnerable = false
	player.health.dash_invulnerable = false
	player.health.revival_invulnerable = false
	player.health._revival_invulnerable_left = 0.0
	player.health.hurt_invulnerable = false
	player.health._hurt_grace_left = 0.0


func _corridor_fall_penalty() -> void:
	var corridor := await _new_corridor()
	var player: Player = corridor.player
	# 先站到竞技场平台北缘内侧，让坠落边界记录这里为安全平台。
	player.health.health = 100.0
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(10.0, 0.2, -38.0)
	await _frames(24)
	# 从平台北缘（回廊入口两侧）掉下去。
	player.velocity = Vector3(0.0, -8.0, 0.0)
	player.global_position = Vector3(10.0, -13.0, -34.5)
	var lost := await _until(func() -> bool: return player.health.health < 100.0, 120)
	await _frames(12)
	_check("corridor: falling off the boss arena costs exactly 20 true HP",
		lost and is_equal_approx(player.health.health, 80.0) and not player.health.is_dead(),
		"hp=%.1f" % player.health.health)
	_check("corridor: fall is tagged abyss and the player is back on the arena platform",
		player.health.last_damage_context.get("tag") == &"abyss"
		and player.global_position.y > -0.5
		and player.global_position.distance_to(Vector3(10.0, 0.0, -38.0)) < 1.4
		and not corridor.fallen,
		"pos=%s tag=%s" % [str(player.global_position), str(player.health.last_damage_context.get("tag", ""))])
	await _free(corridor)


func _corridor_held_forward_recovery() -> void:
	# 真实操作回归：按住前进走出平台边沿后，归位点必须离边沿有余量，
	# 且站稳锁定期间即使仍按住前进，也不能立刻再次走下平台。
	var corridor := await _new_corridor()
	var player: Player = corridor.player
	player.health.health = 100.0
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(10.0, 0.2, -38.0)
	player.rotation.y = PI
	await _frames(24)
	Input.action_press("move_forward")
	var fell := await _until(func() -> bool: return player.health.health < 100.0, 180)
	var hp_after := player.health.health
	await _frames(30)
	Input.action_release("move_forward")
	_check("corridor: holding forward after fall recovery stays on the platform instead of walking off again",
		fell and is_equal_approx(hp_after, 80.0) and player.global_position.y > -0.5
		and player.global_position.z < -35.9 and player.is_on_floor(),
		"hp=%.1f pos=%s floor=%s" % [hp_after, str(player.global_position), str(player.is_on_floor())])
	await _frames(4)
	await _free(corridor)


func _corridor_abyss_revive() -> void:
	var corridor := await _new_corridor()
	var player: Player = corridor.player
	player.health.health = 20.0
	player.health.lethal_guard = func(_ctx: Dictionary) -> float: return 50.0
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(10.0, 0.2, -38.0)
	await _frames(24)
	player.velocity = Vector3(0.0, -8.0, 0.0)
	player.global_position = Vector3(10.0, -13.0, -34.5)
	var reviving := await _until(func() -> bool: return is_instance_valid(corridor.revive_sequence), 120)
	var sequence: PlayerReviveSequence = corridor.revive_sequence if reviving else null
	_check("corridor: lethal fall is converted into the abyss revive cut (not a death)",
		reviving and not player.health.is_dead() and not corridor.fallen
		and sequence._cause == &"abyss" and is_instance_valid(sequence.shatter)
		and sequence.shatter.is_abyss_fall(),
		"reviving=%s hp=%.1f" % [str(reviving), player.health.health])
	var landed := await _until(func() -> bool:
		return is_instance_valid(corridor.revive_sequence) and is_instance_valid(corridor.revive_sequence.reassembly), 320)
	_check("corridor: abyss shatter hands the revived player back to the arena platform for reassembly",
		landed and player.global_position.y > -1.0
		and player.global_position.distance_to(Vector3(10.0, 0.0, -38.0)) < 1.4,
		"pos=%s" % str(player.global_position))
	var done := await _until(func() -> bool: return not is_instance_valid(corridor.revive_sequence), 420)
	await _frames(2)
	_check("corridor: revive finishes on solid floor with control, melee and 1s grace",
		done and not corridor.fallen and not player.health.is_dead()
		and not player.cinematic_locked and player.global_position.y > -0.5
		and is_equal_approx(player.health.health, 50.0)
		and player.melee.visible and player.melee.is_processing()
		and player.health.revival_invulnerable
		and player.health.revival_invulnerable_remaining() > 0.8,
		"pos=%s hp=%.1f" % [str(player.global_position), player.health.health])
	await _free(corridor)


func _corridor_abyss_death() -> void:
	var corridor := await _new_corridor()
	var player: Player = corridor.player
	player.health.health = 20.0
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(10.0, 0.2, -38.0)
	await _frames(24)
	player.velocity = Vector3(0.0, -8.0, 0.0)
	player.global_position = Vector3(10.0, -13.0, -34.5)
	var died := await _until(func() -> bool: return corridor.fallen and player.health.is_dead(), 120)
	_check("corridor: unguarded lethal fall plays the abyss death shatter (tag abyss)",
		died and is_instance_valid(corridor.death_shatter) and corridor.death_shatter.is_active()
		and corridor.death_shatter.is_abyss_fall()
		and player.health.last_damage_context.get("tag") == &"abyss",
		"fallen=%s tag=%s" % [str(corridor.fallen), str(player.health.last_damage_context.get("tag", ""))])
	await _free(corridor)


func _duel_hud_revive() -> void:
	var corridor := await _new_corridor()
	var player: Player = corridor.player
	corridor.reconstituted = true
	if is_instance_valid(corridor._end_wall):
		corridor._end_wall.queue_free()
	await _frames(2)
	corridor._start_duel()
	await _frames(4)
	var encounter := corridor.encounter as DoppelgangerSpawn
	var ready := is_instance_valid(encounter) and is_instance_valid(encounter.hud)
	if ready:
		# 跳过开场演出直接进入战斗状态，验证真实战斗 HUD 下的坠落复活。
		encounter._unlock_player()
		encounter.boss.set_combat_active(true)
		encounter.boss.set_physics_process(false)
		encounter.phase = DoppelgangerSpawn.Phase.COMBAT
		encounter.hud.set_combat_visible(true)
		await _frames(3)
	_check("duel: forced combat state shows the ClimaxCombatHUD", ready
		and encounter.hud.combat_visible and encounter.hud.combat_root.visible)
	player.health.health = 20.0
	player.health.lethal_guard = func(_ctx: Dictionary) -> float: return 50.0
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(10.0, 0.2, -38.0)
	await _frames(24)
	player.velocity = Vector3(0.0, -8.0, 0.0)
	player.global_position = Vector3(10.0, -13.0, -34.5)
	var reviving := await _until(func() -> bool: return is_instance_valid(corridor.revive_sequence), 120)
	await _frames(3)
	_check("duel: abyss revive hides the combat HUD and blocks both pause menus during the cut",
		reviving and not encounter.hud.combat_root.visible
		and encounter.hud.pause_menu.input_blocked and corridor.pause_menu.input_blocked
		and corridor.revive_sequence._cause == &"abyss",
		"reviving=%s combat_root=%s hud_block=%s pause_block=%s" % [str(reviving),
			str(encounter.hud.combat_root.visible), str(encounter.hud.pause_menu.input_blocked),
			str(corridor.pause_menu.input_blocked)])
	var done := await _until(func() -> bool: return not is_instance_valid(corridor.revive_sequence), 700)
	await _frames(2)
	_check("duel: revive restores combat HUD, pause input and first-person control on the arena",
		done and not corridor.fallen and not player.health.is_dead()
		and encounter.phase == DoppelgangerSpawn.Phase.COMBAT
		and encounter.hud.combat_root.visible and not encounter.hud.pause_menu.input_blocked
		and not corridor.pause_menu.input_blocked and not player.cinematic_locked
		and player.global_position.y > -0.5
		and player.global_position.distance_to(Vector3(10.0, 0.0, -38.0)) < 1.4,
		"done=%s pos=%s combat_root=%s" % [str(done), str(player.global_position),
			str(encounter.hud.combat_root.visible)])
	await _free(corridor)


func _wrath_boss_lava_penalty() -> void:
	var stage := await _new_wrath_boss()
	var player := stage.player
	var valley := stage.geometry.get_node_or_null("BossValley") as Node3D
	_check("wrath boss valley: the boss arena installs the shared fall boundary",
		is_instance_valid(valley) and is_instance_valid(stage.geometry.get("void_fall")))
	player.health.health = 100.0
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(5.0, 0.2, 3.0)
	await _frames(24)
	# 跌进熔炉谷地东侧的熔岩槽。
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(25.0, -1.5, 0.0)
	var lost := await _until(func() -> bool: return player.health.health < 100.0, 240)
	await _frames(20)
	_check("wrath boss valley: falling into lava costs exactly 20 true HP once",
		lost and is_equal_approx(player.health.health, 80.0) and not player.health.is_dead()
		and player.health.last_damage_context.get("tag") == &"abyss",
		"hp=%.1f tag=%s" % [player.health.health, str(player.health.last_damage_context.get("tag", ""))])
	var local := valley.to_local(player.global_position)
	_check("wrath boss valley: recovery returns the player onto the shelf (never the lava bed)",
		player.global_position.y > -0.5 and local.y > -0.5
		and not bool(valley.call("_inside_lava", local))
		and player.global_position.distance_to(Vector3(5.0, 0.0, 3.0)) < 1.4,
		"pos=%s local=%s" % [str(player.global_position), str(local)])
	await _frames(30)
	_check("wrath boss valley: recovered player is not damaged again by standing safely",
		is_equal_approx(player.health.health, 80.0), "hp=%.1f" % player.health.health)
	await _free(stage)


func _wrath_boss_lava_revive() -> void:
	var stage := await _new_wrath_boss()
	var player := stage.player
	player.health.health = 20.0
	player.health.lethal_guard = func(_ctx: Dictionary) -> float: return 50.0
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(5.0, 0.2, 3.0)
	await _frames(24)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(25.0, -1.5, 0.0)
	var reviving := await _until(func() -> bool: return stage.is_reviving(), 240)
	var sequence: PlayerReviveSequence = stage.revive_sequence if reviving else null
	_check("wrath boss valley: lethal lava fall uses the abyss revive cut",
		reviving and not player.health.is_dead() and not stage.fallen
		and sequence._cause == &"abyss" and is_instance_valid(sequence.shatter)
		and sequence.shatter.is_abyss_fall(),
		"reviving=%s hp=%.1f" % [str(reviving), player.health.health])
	var landed := await _until(func() -> bool:
		return is_instance_valid(stage.revive_sequence) and is_instance_valid(stage.revive_sequence.reassembly), 320)
	_check("wrath boss valley: abyss revive hands the player back to the shelf for reassembly",
		landed and player.global_position.y > -1.0, "pos=%s" % str(player.global_position))
	var done := await _until(func() -> bool: return not stage.is_reviving(), 420)
	await _frames(20)
	_check("wrath boss valley: revive finishes on the shelf, stays alive and takes no lava ticks",
		done and not stage.fallen and not player.health.is_dead()
		and not player.cinematic_locked and player.global_position.y > -0.5
		and player.global_position.distance_to(Vector3(5.0, 0.0, 3.0)) < 1.4,
		"pos=%s hp=%.1f" % [str(player.global_position), player.health.health])
	await _free(stage)


func _wrath_boss_lava_death() -> void:
	var stage := await _new_wrath_boss()
	var player := stage.player
	player.health.health = 20.0
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(5.0, 0.2, 3.0)
	await _frames(24)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(25.0, -1.5, 0.0)
	var died := await _until(func() -> bool: return stage.fallen and player.health.is_dead(), 240)
	_check("wrath boss valley: unguarded lethal lava fall plays the abyss death shatter",
		died and is_instance_valid(stage.death_shatter) and stage.death_shatter.is_active()
		and stage.death_shatter.is_abyss_fall()
		and player.health.last_damage_context.get("tag") == &"abyss",
		"fallen=%s shatter=%s tag=%s" % [str(stage.fallen),
			str(is_instance_valid(stage.death_shatter) and stage.death_shatter.is_abyss_fall()),
			str(player.health.last_damage_context.get("tag", ""))])
	await _free(stage)


## 正式版进场路径：RunDirector.install_stage 加载终局回廊并 restore_player，
## 验证正式流程中的坠落归位与深渊死亡演出和沙盒 / 单场景测试一致。
func _formal_installed_corridor_fall() -> void:
	get_tree().current_scene = null
	RunDirector.floor_index = 4
	RunDirector.room_index = 0
	RunDirector.active = false
	var err := RunDirector.install_stage(load(RunDirector.scene_path()) as PackedScene)
	await _frames(4)
	var corridor := get_tree().current_scene
	var installed: bool = err == OK and is_instance_valid(corridor) \
		and corridor.get_script() != null \
		and String((corridor.get_script() as Script).resource_path) == "res://zone/threshold_corridor.gd"
	_check("formal flow: RunDirector installs the threshold corridor with its fall boundary",
		installed and is_instance_valid(corridor.get("void_fall")) and is_instance_valid(corridor.get("player")),
		"err=%d scene=%s" % [err, str(corridor)])
	if not installed:
		get_tree().current_scene = null
		return
	var player: Player = corridor.get("player")
	player.health.health = 100.0
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(10.0, 0.2, -38.0)
	await _frames(24)
	player.velocity = Vector3(0.0, -8.0, 0.0)
	player.global_position = Vector3(10.0, -13.0, -34.5)
	var lost := await _until(func() -> bool: return player.health.health < 100.0, 120)
	await _frames(12)
	_check("formal flow: falling off the final arena returns the player to the platform (-20 HP)",
		lost and is_equal_approx(player.health.health, 80.0) and not player.health.is_dead()
		and player.global_position.y > -0.5
		and player.global_position.distance_to(Vector3(10.0, 0.0, -38.0)) < 1.4,
		"hp=%.1f pos=%s" % [player.health.health, str(player.global_position)])
	player.health.health = 20.0
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(10.0, 0.2, -38.0)
	await _frames(24)
	player.velocity = Vector3(0.0, -8.0, 0.0)
	player.global_position = Vector3(10.0, -13.0, -34.5)
	var died := await _until(func() -> bool:
		return bool(corridor.get("fallen")) and player.health.is_dead(), 120)
	var shatter = corridor.get("death_shatter")
	_check("formal flow: unguarded lethal fall in the final arena plays the abyss death shatter",
		died and shatter is PlayerDeathShatter and (shatter as PlayerDeathShatter).is_active()
		and (shatter as PlayerDeathShatter).is_abyss_fall()
		and player.health.last_damage_context.get("tag") == &"abyss",
		"fallen=%s tag=%s" % [str(corridor.get("fallen")), str(player.health.last_damage_context.get("tag", ""))])
	corridor.queue_free()
	RunDirector.current_stage = null
	get_tree().current_scene = null
	await _frames(4)
