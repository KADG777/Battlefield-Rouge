extends Node3D

var failed := 0
var checks := 0

func _ready() -> void:
	var stage := preload("res://maps/realms/sorrow_boss.tscn").instantiate() as RealmStage
	add_child(stage)
	var realm := stage.geometry as SorrowRealm
	var boss := stage.boss as SorrowMonolith
	var player := stage.player
	var court := realm._court as SorrowRealm.WHALE_BASIN
	var visual := boss.visual as SorrowMonolithVisual
	boss.action_left = 150.0
	_check("production scene installs an enlarged whale and snow",is_equal_approx(visual.whale.scale.x,1.3) and realm.rain.emitting and realm.rain.process_material is ParticleProcessMaterial)
	player.recover_from_fall(Vector3(0,0.05,-3))
	for i in 9:
		await get_tree().physics_frame
	boss._spawn_tide()
	var health_before := player.health.health
	Input.action_press("jump")
	await get_tree().physics_frame
	Input.action_release("jump")
	for i in 35:
		await get_tree().physics_frame
	var waves := stage.get_children().filter(func(child: Node): return child is SorrowTide)
	var crest := waves[0] as SorrowTide
	_check("a normal jump clears the advancing giant wave in shallow water",
		crest.radius>7.0 and not crest.hit_player and player.health.health == health_before)
	boss._clear_owned()
	player.recover_from_fall(Vector3(1,0.08,-14.0))
	player.rotation.y = 0.0
	var start := player.global_position
	var ripple_count := realm.ripple_count
	Input.action_press("move_forward")
	for i in 400:
		await get_tree().physics_frame
		if player.global_position.z < -32.0:
			break
	Input.action_release("move_forward")
	print("PALACE WALK ",start," -> ",player.global_position," grounded=",player.is_on_floor())
	_check("walk through the open cut into the hall without jumping",start.z-player.global_position.z > 17.0 and player.is_on_floor())
	_check("water and movement ripples continue inside the hall",realm.is_over_water(player.global_position,0.2) and realm.ripple_count>ripple_count)
	var hall_vortex := realm.spawn_whirlpool(player.global_position)
	_check("boss can still cast in the flooded hall",hall_vortex.z < -29 and hall_vortex!=Vector3.INF)
	realm.clear_whirlpools()
	_check("stone fragments drift at the rising water surface",court._flotsam.size()==12 and court._flotsam[0].position.y>0.10 and not court._flotsam[0].transform.is_equal_approx(court._rest[0]))
	# Approach from the water using the normal movement and jump actions.
	for deck in realm.platforms:
		player.recover_from_fall(Vector3(deck.position.x,0.04,deck.position.z+3.65))
		for i in 8:
			await get_tree().physics_frame
		Input.action_press("move_forward")
		for i in 7:
			await get_tree().physics_frame
		for hop in 3:
			Input.action_press("jump")
			await get_tree().physics_frame
			Input.action_release("jump")
			for i in 43:
				await get_tree().physics_frame
				if player.position.z <= deck.position.z+0.20:
					Input.action_release("move_forward")
			if not Input.is_action_pressed("move_forward"):
				break
		Input.action_release("move_forward")
		for i in 20:
			await get_tree().physics_frame
		var on_deck := false
		for i in player.get_slide_collision_count():
			on_deck = on_deck or player.get_slide_collision(i).get_collider()==deck
		var at := player.global_position
		# Floor snapping may hold a resting character without a new slide collision.
		for offset: Vector3 in [Vector3.ZERO,Vector3.RIGHT*0.13,Vector3.FORWARD*0.13]:
			var probe := PhysicsRayQueryParameters3D.create(at+offset+Vector3.UP*0.16,at+offset-Vector3.UP*0.32,CollisionLayers.WORLD)
			var hit := get_world_3d().direct_space_state.intersect_ray(probe)
			on_deck = on_deck or hit.get("collider")==deck
		print("REFUGE ",deck.name," feet=",at," ground=",on_deck)
		_check("jump from the water onto %s and stay above the tide" % deck.name,
			on_deck and player.is_on_floor() and at.y>deck.position.y*2.0-0.14)
	player.recover_from_fall(Vector3(1,0.08,-32))
	# Hold the attack deadline to exercise a complete unbroken lap with real
	# movement and collisions, independently of the scripted combat dives.
	var visited := {}
	var passed := 0
	var previous := boss._channel_index
	for i in 2750:
		await get_tree().physics_frame
		var point := boss.position
		if absf(point.x)>5 and absf(point.z)>5:
			visited[Vector2i(signi(roundi(point.x)),signi(roundi(point.z)))]=true
		if boss._channel_index != previous:
			passed += 1
			previous = boss._channel_index
		if passed>SorrowMonolith.CHANNEL.size():
			break
	_check("whale swims past every platform and rounds all four sides",visited.size()==4 and passed>SorrowMonolith.CHANNEL.size())
	var freeze_point := boss.position
	boss.boon_time_scale = 0
	for i in 8:
		await get_tree().physics_frame
	_check("time stop also freezes the patrol",boss.position.is_equal_approx(freeze_point))
	boss.boon_time_scale = 1.0
	boss.health.apply_damage(5000,Hitbox.BodyPart.BODY,player,{"true_damage":true})
	await get_tree().physics_frame
	_check("dry hall retains the waterlogged sections of fallen masonry",court._cascades.visible and court._flotsam[0].transform.is_equal_approx(court._rest[0]) and not realm.water.visible)
	stage.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("WHALE BASIN: %d checks, %d failed" % [checks,failed])
	get_tree().quit(int(failed>0))

func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failed += 1
	print("%s %s" % ["PASS" if passed else "FAIL",label])
