extends Node
## Actual Fear campaign, physical bridge route, gate input, fatal fall and retry.
var checks := 0
var failures := 0
var output := ""

func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed: failures += 1
	print("%s %s" % ["PASS" if passed else "FAIL",label])

func frames(count: int) -> void:
	for i in count: await get_tree().physics_frame

func choose(stage: RealmStage) -> void:
	if stage.awaiting_entry_boon and is_instance_valid(stage.talent_orb):
		stage.claim_talent()
		await frames(3)
	if is_instance_valid(stage.selection):
		var picker := stage.selection
		if picker._offered.is_empty(): picker._skip_empty()
		else:
			picker._choose(picker._offered[0])
			picker.confirm_replacement(true)
	elif is_instance_valid(stage.hammer_selection):
		var hpicker := stage.hammer_selection
		if not hpicker.has_method("choose_index") or not hpicker.call("choose_index", 0):
			hpicker._skip_empty()
	elif is_instance_valid(stage.resonance_selection):
		var rpicker := stage.resonance_selection
		if not rpicker._offered.is_empty():
			rpicker._choose(rpicker._offered[0])
		else:
			rpicker._skip_empty()
	await frames(3)

func stop_attacks(stage: RealmStage) -> void:
	for enemy in stage.enemies: enemy.set_physics_process(false)
	# Scripted walking/aiming must not be rotated by the real desktop mouse.
	stage.player.set_process_unhandled_input(false)
	stage.player.health.invulnerable = true

func capture(name: String) -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless": return
	await get_tree().create_timer(0.7,true,false,true).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(output)
	check("native capture " + name,get_viewport().get_texture().get_image().save_png(output.path_join(name+".png")) == OK)

func advance_crossing(stage: RealmStage) -> void:
	var wave := stage.current_wave()
	var route: Array[Vector2] = [Vector2(0, 18)]
	if wave == 2:
		route.assign([Vector2(0, 10.25), Vector2(FearRealm.EAST_BRIDGE_X, 10.25),
			Vector2(FearRealm.EAST_BRIDGE_X, -10.2), Vector2(0, -10.2), Vector2(0, -14.5)])
	var hp := stage.player.health.health
	for target in route:
		if not await walk_to_waypoint(stage.player, target, hp):
			check("walk to choir marker %s stopped at %s" % [target, stage.player.position], false)
			return
	await frames(3)
	stop_attacks(stage)
	check("crossing advances exactly one wave without a fall", stage.current_wave() == wave + 1
		and is_equal_approx(hp, stage.player.health.health))


func walk_to_gate(stage: RealmStage) -> void:
	var player := stage.player
	player._visual_kick = Vector2.ZERO
	var route: Array[Vector2] = []
	var realm := stage.geometry as FearRealm
	if realm != null:
		var shift := FearRealm.REAR_EXTENSION if realm.broken_crossing else 0.0
		route.append(Vector2(0.0, FearRealm.STAIR_END - shift - 0.6))
	route.append(Vector2(stage.gate.position.x, stage.gate.position.z + 1.4))
	var starting_health := player.health.health
	var reached := true
	for target in route:
		if not await walk_to_waypoint(player, target, starting_health):
			reached = false
			print("WALK STOP: ", player.position, " before ", target)
			break
	await frames(2)
	check("real Player walks across Fear bridges to reachable gate without falling",
		reached and not stage.fallen and is_equal_approx(player.health.health, starting_health)
		and player.global_position.distance_to(stage.gate.global_position) <= 3.0)


func walk_to_waypoint(player: Player, target: Vector2, starting_health: float) -> bool:
	var arrived := false
	Input.action_press("move_forward")
	for tick in 780:
		if player.health.health < starting_health:
			break
		if Vector2(player.position.x, player.position.z).distance_to(target) < 0.28:
			arrived = true
			break
		player.aim_at(Vector3(target.x, player.eye_position().y, target.y))
		await get_tree().physics_frame
	Input.action_release("move_forward")
	return arrived

func interact() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await get_tree().process_frame
	event = InputEventAction.new()
	event.action = &"interact"
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func wait_stage(previous: Node) -> void:
	for frame in 600:
		if is_instance_valid(RunDirector.current_stage) and RunDirector.current_stage != previous: return
		await get_tree().process_frame

func _ready() -> void:
	# the realm intro panel is a UI concern; these tests only care about the flow
	MetaProgression.introduced_realms.assign([0,1,2,3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	await get_tree().process_frame
	get_tree().current_scene = null
	RunDirector.randomize_realm_order = false
	RunDirector.begin_run(19140)
	check("explicit Fear diagnostic route keeps its focused order",RunDirector.order == [1,0,2,3] and RunDirector.scene_path().ends_with("fear_1.tscn"))
	check("actual first Fear stage installs",RunDirector.install_stage(load(RunDirector.scene_path())) == OK)
	for room in 6:
		await frames(8)
		var stage := RunDirector.current_stage as RealmStage
		if stage == null:
			check("campaign stage remains available",false)
			break
		stop_attacks(stage)
		await choose(stage)
		stop_attacks(stage)
		check("Fear room %d retains intended progression" % room,stage.realm == 1 and stage.room_index == room and not stage.request_exit())
		if stage.rest_room:
			check("Fear sanctuary arrives empty with its altar waiting",stage.enemies.is_empty() and stage.rest_altar_pending())
			stage.player.health.health = stage.player.health.max_health * 0.3
			var expected_after := minf(stage.player.health.max_health,
				stage.player.health.health + ceilf(stage.player.health.max_health * RealmStage.REST_HEAL_FRACTION))
			stage.player.position = stage.geometry.call("rest_position")
			check("Fear sanctuary restores 50% max HP", stage.request_rest() and is_equal_approx(stage.player.health.health, expected_after))
		elif stage.shop_room:
			check("Fear shop stop arrives empty with doors open", stage.enemies.is_empty() and stage.exit_ready)
		else:
			var clear_guard := 0
			while not stage.cleared and clear_guard < 12:
				clear_guard += 1
				for enemy in stage.enemies.duplicate():
					if is_instance_valid(enemy) and not enemy.health.is_dead():
						enemy.health.apply_damage(100000,Hitbox.BodyPart.BODY,stage.player,{"true_damage":true})
				await frames(4)
				if stage.awaiting_crossing_advance():
					await advance_crossing(stage)
			if not stage.boss_room:
				if stage.orb_pending():
					stage.claim_talent()
					for _f in 4:
						await get_tree().physics_frame
				var instant_reward := stage.room_reward in [
					DoorRewardMarker.Reward.VITALITY,
					DoorRewardMarker.Reward.MIND_DUST,
					DoorRewardMarker.Reward.RIFT,
					DoorRewardMarker.Reward.SHOP,
				]
				if not instant_reward:
					check("clear offers reward before gate unlock",stage.cleared and (is_instance_valid(stage.selection) or is_instance_valid(stage.hammer_selection) or is_instance_valid(stage.resonance_selection)) and not stage.exit_ready)
					await choose(stage)
				check("all convex fragment shapes were prepared before combat",FearShatter._collision_shapes.size() == 56)
				var bursts: Array[FearShatter] = []
				for child in stage.get_children():
					if child is FearShatter: bursts.append(child)
				check("deaths share immutable collision shapes with independent bodies",bursts.size() >= 2 and bursts[0].pieces[0] != bursts[1].pieces[0] and bursts[0].pieces[0].get_child(1).shape == bursts[1].pieces[0].get_child(1).shape)
			else:
				check("Fear boss requires real shard before next realm",is_instance_valid(stage.shard) and not stage.exit_ready)
				if is_instance_valid(stage.shard): stage.player.position = stage.shard.position
				await frames(5)
		check("reward, shard or sanctuary reveals explicit next-room portal",stage.exit_ready and stage._gate_label.text.contains("进入"))
		if room == 0: await capture("exit-guide")
		await walk_to_gate(stage)
		await capture("gate-room-%d" % room)
		check("HUD marks unlocked portal and interaction",stage.hud._exit_hint.visible and stage.hud._exit_hint.text.contains("进入"))
		await interact()
		await wait_stage(stage)
		check("real interaction advances room without teleporting to gate",RunDirector.current_stage != stage)
	await frames(8)
	var next := RunDirector.current_stage as RealmStage
	check("final Fear exit loads Sloth next with Fear shard retained",is_instance_valid(next) and next.realm == 0 and next.player.fragments.has_shard(1))
	await capture("next-realm")
	# Fall outside the finite Area: actual gravity must still kill through shields.
	RunDirector.begin_run(19141)
	RunDirector.install_stage(load(RunDirector.scene_path()))
	await frames(8)
	var falling := RunDirector.current_stage as RealmStage
	stop_attacks(falling)
	await choose(falling)
	falling.player.health.dash_invulnerable = true
	falling.player.health.grant_shield(500)
	falling.player.health.lethal_guard = func(_context): return 100.0
	var before_fall := falling.player.health.health
	falling.player.position = Vector3(130,3,0)
	for tick in 180:
		if falling.player.health.health < before_fall: break
		await get_tree().physics_frame
	await frames(3)
	check("Area-external fall costs exactly twenty HP despite immunity and shield",not falling.fallen and is_equal_approx(falling.player.health.health,before_fall-20) and falling.player.position.y > -1)
	await frames(45)
	check("one fall cannot charge repeated HP penalties",is_equal_approx(falling.player.health.health,before_fall-20))
	await capture("fall-recovered")
	# Revival talents answer a lethal fall now; drop the test guard so the next
	# fall (15 HP < 20 penalty) is a genuine abyss death with no revival charge.
	falling.player.health.lethal_guard = Callable()
	falling.player.health.health = 15
	falling.player.position = Vector3(130,3,0)
	for tick in 180:
		if falling.fallen: break
		await get_tree().physics_frame
	await frames(3)
	check("insufficient HP still records one genuine abyss death",falling.fallen and falling.player.health.is_dead() and RunDirector.last_death_cause == &"abyss")
	check("fatal fall triggers third-person shatter without death popup",
		not falling.hud._death_panel.visible
		and is_instance_valid(falling.death_shatter) and falling.death_shatter.is_active())
	await capture("fatal-fall")
	for frame in 600:
		if get_tree().current_scene is StasisHub:
			break
		await get_tree().physics_frame
	var return_hub := get_tree().current_scene as StasisHub
	check("fatal fall routes automatically to post-death StasisHub",
		return_hub != null and return_hub.hub_reason == "post_death")
	if return_hub != null:
		for frame in 600:
			if not return_hub.is_reassembling():
				break
			await get_tree().physics_frame
		return_hub.confirm_armory_pickup(false)
		return_hub._request_departure()
		for frame in 900:
			if is_instance_valid(RunDirector.current_stage) and RunDirector.current_stage != falling:
				break
			await get_tree().process_frame
	check("departing post-death Hub restarts the explicit Fear diagnostic route",
		is_instance_valid(RunDirector.current_stage) and RunDirector.current_stage != falling
		and RunDirector.scene_path().ends_with("fear_1.tscn") and not RunDirector._dead)
	get_tree().paused = false
	if is_instance_valid(RunDirector.current_stage): RunDirector.current_stage.queue_free()
	RunDirector.current_stage = null
	get_tree().current_scene = null
	RunDirector.active = false
	await frames(3)
	OS.delay_msec(250)
	print("FEAR PLAYTEST: %s (%d checks, %d failures)" % ["ALL PASSED" if failures == 0 else "FAIL",checks,failures])
	get_tree().quit(0 if failures == 0 else 1)
