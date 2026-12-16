extends Node3D
var checks := 0
var failed := 0
var defeats := 0
var player: Player
var realm: SorrowRealm
var boss: SorrowMonolith
func _ready() -> void:
	await _run()
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	OS.delay_msec(250)
	await get_tree().process_frame
	print("SORROW MONOLITH: %d checks, %d failed" % [checks,failed])
	get_tree().quit(0 if failed == 0 else 1)
func _run() -> void:
	realm = SorrowRealm.new()
	realm.boss_arena = true
	add_child(realm)
	player = preload("res://actors/player/player.tscn").instantiate()
	player.position = Vector3(0,0,10)
	add_child(player)
	# Undertow refreshes Stats. A direct Health override would revert to 100 HP
	# and a late rain hit could kill the only target during the vortex windup.
	player.stats.set_modifier(&"test_survival", {
		Stats.MAX_SHIELD: {"mul": 0.0},
		Stats.MAX_HEALTH: {"add": 10000.0 - player.stats.get_value(Stats.MAX_HEALTH)},
	})
	realm.set_player(player)
	boss = preload("res://actors/boss/sorrow_monolith/sorrow_monolith.tscn").instantiate()
	boss.arena = realm
	add_child(boss)
	boss.setup(player,[])
	player.boons.register_enemy(boss)
	boss.realm_defeated.connect(func(id:int): defeats += 1 if id == 3 else 100)
	await _frames(4)
	_check("giant keeps real Enemy/Health and original crystal skeleton",boss.is_boss and is_equal_approx(boss.health.health,6000.0) and boss.visual.skeleton.get_bone_count() == 24)
	boss.begin_move(SorrowMonolith.Move.TIDE)
	await _frames(35)
	_check("wave remains telegraphed before release",boss.tides_released == 0 and boss.action == 1)
	_check("undertow drags wading movement to 0.72x while the tide gathers",is_equal_approx(player.realm_effects.move_multiplier,0.72))
	var before := player.health.health
	await _frames(85)
	_check("real full-room tide hits grounded player",boss.tides_released == 1 and player.health.health < before and player.health.last_damage_context.get("tag") == &"sorrow_tide")
	_check("tide pushes actual player with collision motion",player.position.z > 10.2)
	var tide: SorrowTide = get_children().filter(func(node: Node): return node is SorrowTide)[0]
	_check("full-room attack uses the tall blue breaking crest",tide.crest_height == 1.8 and is_equal_approx(tide.damage, SorrowMonolith.TIDE_DAMAGE) and tide.radius>10.0)
	player.position = Vector3(0,0,10)
	boss.begin_move(SorrowMonolith.Move.RAIN)
	before = player.health.health
	await _frames(70)
	var bolts := get_children().filter(func(n:Node):return n is SorrowGlob)
	var closing: float = bolts[0].global_position.distance_to(player.global_position) if bolts.size() > 0 else 99.0
	await _frames(3)
	_check("rain fires two aimed slowing bolts at the player",bolts.size() == 2 and boss.globs_fired == 2 and bolts[0].global_position.distance_to(player.global_position) < closing)
	await _frames(42)
	_check("locked rain launches 25 actual downward projectiles",boss.tears_released == 25)
	_check("center tear damages actual player hitbox",player.health.health < before)
	# Finish the rain case before measuring damage from the locked slap.
	boss._clear_owned()
	player.recover_from_fall(Vector3(0,0.05,10))
	boss.begin_move(SorrowMonolith.Move.SLAP)
	var locked := boss.locked_point
	player.position += Vector3.RIGHT * (SorrowMonolith.SLAP_REACH + 1.2)
	before = player.health.health
	await _frames(70)
	_check("slap aim remains locked and can be dodged",boss.locked_point.is_equal_approx(locked) and player.health.health == before)
	boss.begin_move(SorrowMonolith.Move.SLAP)
	before = player.health.health
	await _frames(70)
	_check("slap punishes staying in marked area",player.health.health < before and boss.slaps == 2)
	boss.action = 2
	boss.action_left = 0.001
	await _frames(1)
	_check("phase 1 recovery tightens to 0.9s",boss.action == 3 and is_equal_approx(boss.action_left,0.9))
	boss.boon_time_scale = 0
	var water_before := realm.water_level
	var timer_before := boss.action_left
	await _frames(10)
	_check("local time stop freezes rising water and boss deadline",realm.water_level == water_before and boss.action_left == timer_before)
	boss.boon_time_scale = 1
	var hp_before := boss.health.health
	player.weapon._shoot_ray(boss.position+Vector3(0,2,8),Vector3.FORWARD)
	_check("actual gun ray damages giant",boss.health.health < hp_before)
	var cries_before := boss.cries
	boss.begin_move(SorrowMonolith.Move.CRY)
	await _frames(125)
	_check("weeping cry expands and lands on the open player",boss.cries == cries_before+1 and boss.action != 1 and player.realm_effects.monochrome > 0.9)
	var choke: Dictionary = player.realm_effects.effects.get(boss.effect_key,{})
	_check("cry chokes reload to 0.55x and stretches cooldowns 1.6x for 2.2s",is_equal_approx(float(choke.get("reload_multiplier",1.0)),0.55) and is_equal_approx(float(choke.get("cooldown_multiplier",1.0)),1.6) and float(choke.get("duration",0.0)) > 1.0 and float(choke.get("duration",0.0)) <= 2.2)
	player.position = Vector3(0,0,10)
	boss.begin_move(SorrowMonolith.Move.RAIN)
	player.position = Vector3(2.5,0,10)
	var drift := player.global_position.distance_to(boss.locked_point)
	await _frames(80)
	_check("rain release drags the wading player back toward the mark",player.global_position.distance_to(boss.locked_point) < drift-0.2)
	_check("water effects preserve the unshielded test target",player.health.max_health == 10000.0 and player.health.max_shield == 0.0 and not player.health.is_dead())
	boss._clear_owned()
	# --- Move.VORTEX: the #286 core trap, now cast by the monolith ---
	realm.clear_whirlpools()
	boss._vortex_cooldown = 20.0
	player.recover_from_fall(Vector3(0,0.05,10))
	boss.begin_move(SorrowMonolith.Move.VORTEX)
	await _frames(12)
	_check("phase 1 vortex holds a swirling telegraph through its windup",boss.action == 1 and boss.vortices_released == 0 and is_instance_valid(boss.tell))
	var spin_before: float = boss.tell.rotation.y
	await _frames(3)
	_check("the vortex telegraph actually rotates as the water gathers",not is_equal_approx(boss.tell.rotation.y,spin_before))
	await _frames(75)
	_check("phase 1 vortex release opens exactly one real whirlpool",boss.vortices_released == 1 and realm.active_whirlpool_count() == 1 and boss.tell == null)
	realm.clear_whirlpools()
	var dry_platforms_clear := true
	for probe in [Vector3(8,1.3,14), Vector3(11.3,0.05,14)]:
		player.recover_from_fall(probe)
		boss.begin_move(SorrowMonolith.Move.VORTEX)
		await _frames(2)
		if boss._vortex_points.is_empty():
			dry_platforms_clear = false
			break
		var platform_spot: Vector3 = boss._vortex_points[0]
		if absf(platform_spot.x) > 16.5 or absf(platform_spot.z) > 20.5:
			dry_platforms_clear = false
		for platform in realm.platforms:
			var dx := maxf(absf(platform_spot.x-platform.global_position.x)-2.0,0.0)
			var dz := maxf(absf(platform_spot.z-platform.global_position.z)-2.0,0.0)
			if dx*dx+dz*dz < SorrowMonolith.VORTEX_RADIUS*SorrowMonolith.VORTEX_RADIUS-0.01:
				dry_platforms_clear = false
		boss._clear_tell()
	_check("vortex radius stays clear of every dry platform box",dry_platforms_clear)
	realm.clear_whirlpools()
	player.recover_from_fall(Vector3(0,0.05,10))
	boss.begin_move(SorrowMonolith.Move.VORTEX)
	await _frames(80)
	if not _require_funnel("dash escape"):
		return
	var funnel: Vector4 = realm._whirlpools[0]
	player.recover_from_fall(realm.to_global(Vector3(funnel.x,0.05,funnel.y))+Vector3(1.2,0,0))
	await _frames(25)
	_check("a boss-cast funnel pulls the player into its core",player.current_trapped)
	var escaped := player.dash.try_dash()
	await _frames(20)
	_check("one real Shift dash escapes a boss-cast funnel",escaped and not player.current_trapped)
	var vortex_casts: int = boss.vortices_released
	boss._vortex_cooldown = 3.0
	boss.begin_move(SorrowMonolith.Move.VORTEX)
	await _frames(5)
	boss.boon_time_scale = 0
	var vortex_cooldown_before: float = boss._vortex_cooldown
	var vortex_windup_before: float = boss.action_left
	await _frames(12)
	_check("local time stop freezes vortex cooldown and windup",boss._vortex_cooldown == vortex_cooldown_before and boss.action_left == vortex_windup_before and boss.action == 1)
	boss.boon_time_scale = 1
	boss.action = 0
	boss.action_left = 100.0
	boss._clear_tell()
	realm.clear_whirlpools()
	boss.warnings_enabled = false
	boss.begin_move(SorrowMonolith.Move.VORTEX)
	await _frames(10)
	_check("fear deprivation hides the vortex telegraph",boss.tell == null and boss._extra_tells.is_empty() and boss.action == 1)
	await _frames(75)
	_check("a deprived vortex still opens its funnel",boss.vortices_released == vortex_casts+1 and realm.active_whirlpool_count() == 1)
	boss.warnings_enabled = true
	boss._cry_cooldown = 5.0
	boss._vortex_cooldown = 0.0
	realm.clear_whirlpools()
	_check("an expired vortex cooldown makes the next move a vortex",boss._next_move() == SorrowMonolith.Move.VORTEX and is_equal_approx(boss._vortex_cooldown,SorrowMonolith.VORTEX_COOLDOWN))
	_check("the monolith never casts vortex twice in a row",boss._next_move() != SorrowMonolith.Move.VORTEX)
	realm.clear_whirlpools()
	player.recover_from_fall(Vector3(0,0.05,10))
	boss.begin_move(SorrowMonolith.Move.VORTEX)
	await _frames(80)
	if not _require_funnel("expiry"):
		return
	var expiring: Vector4 = realm._whirlpools[0]
	player.recover_from_fall(realm.to_global(Vector3(expiring.x,0.05,expiring.y))+Vector3(0.9,0,0))
	await _frames(22)
	var held_by_vortex := player.current_trapped
	realm.clock += SorrowMonolith.VORTEX_DURATION
	await _frames(3)
	_check("a vortex that outlives its nine seconds releases the player",held_by_vortex and not player.current_trapped and realm.active_whirlpool_count() == 0)
	boss.health.apply_damage(boss.health.health-boss.health.max_health*0.5,Hitbox.BodyPart.BODY,player,{"true_damage":true})
	await _frames(2)
	_check("half health opens phase 2 with a 15 percent non-regenerating shield",boss.boss_phase == 2 and is_equal_approx(boss.health.max_shield,roundf(SorrowMonolith.BASE_HEALTH*0.15)) and boss.health.shield_regeneration_rate == 0.0)
	_check("battle progression raises actual shader water plane",realm.water_level > 0.8 and is_equal_approx(realm.water.position.y,realm.water_level))
	_check("low platform is actually submerged while high platform remains usable",realm.water_level > 0.6 and realm.water_level < 1.2)
	realm.clear_whirlpools()
	player.recover_from_fall(Vector3(0,0.05,10))
	var phase_two_casts: int = boss.vortices_released
	boss.begin_move(SorrowMonolith.Move.VORTEX)
	await _frames(6)
	var twin_count: int = boss._vortex_points.size()
	var twin_separation: float = boss._vortex_points[0].distance_to(boss._vortex_points[1]) if twin_count >= 2 else 0.0
	_check("phase 2 vortex telegraphs two funnels at once",twin_count == 2 and boss.action == 1 and is_instance_valid(boss.tell) and boss._extra_tells.size() == 1)
	await _frames(100)
	_check("phase 2 releases two distinct non-overlapping funnels",boss.vortices_released == phase_two_casts+2 and realm.active_whirlpool_count() == 2 and twin_separation >= SorrowMonolith.VORTEX_RADIUS*2.0-0.01)
	boss._cry_cooldown = 5.0
	boss._vortex_cooldown = 0.0
	_check("phase 2 does not queue a twin vortex when only one slot remains",boss._next_move() != SorrowMonolith.Move.VORTEX)
	var before_full: Array[Vector4] = realm._whirlpools.duplicate()
	var third_spot := realm.spawn_whirlpool(Vector3(-12,0.05,-4),SorrowMonolith.VORTEX_RADIUS,SorrowMonolith.VORTEX_DURATION)
	var fourth_spot := realm.spawn_whirlpool(Vector3(12,0.05,4),SorrowMonolith.VORTEX_RADIUS,SorrowMonolith.VORTEX_DURATION)
	_check("a full arena refuses new funnels instead of evicting live ones",before_full.size() == 2 and third_spot != Vector3.INF and fourth_spot == Vector3.INF and realm.active_whirlpool_count() == SorrowRealm.WHIRLPOOL_LIMIT and realm._whirlpools[0] == before_full[0])
	realm.clear_whirlpools()
	var saved_boss_pos := boss.global_position
	boss.global_position = Vector3(-6,0,16)
	player.recover_from_fall(Vector3(0,0.05,16))
	boss.begin_move(SorrowMonolith.Move.VORTEX)
	await _frames(6)
	var edge_ok := boss._vortex_points.size() == 1 or (boss._vortex_points.size() == 2 and Vector2(boss._vortex_points[0].x-boss._vortex_points[1].x,boss._vortex_points[0].z-boss._vortex_points[1].z).length() >= SorrowMonolith.VORTEX_RADIUS*2.0-0.01)
	_check("basin-edge phase 2 cast never overlaps two funnel radii",edge_ok)
	boss.global_position = saved_boss_pos
	boss._clear_tell()
	realm.clear_whirlpools()
	boss._cry_cooldown = 5.0
	boss._vortex_cooldown = 0.0
	_check("phase 2 shortens the vortex cooldown to 7.5s",boss._next_move() == SorrowMonolith.Move.VORTEX and is_equal_approx(boss._vortex_cooldown,SorrowMonolith.VORTEX_COOLDOWN_PHASE_TWO))
	boss._clear_owned()
	player.health.health = player.health.max_health
	player.recover_from_fall(Vector3(0,0.05,10))
	boss.start_submerge()
	await _frames(6)
	_check("dive begins with no visible target marker and no hittable body",
		boss.submerged and boss.visual.submerged and boss.tell == null and boss._hitboxes.all(func(box: Hitbox): return box.collision_layer == CollisionLayers.NONE))
	await _frames(23)
	var mark := boss._breach_point
	_check("red warning locks beneath the player before the breach",
		is_instance_valid(boss.tell) and boss.tell.material_override.shader == SorrowMonolith.BREACH_WARNING and Vector2(mark.x,mark.z).is_equal_approx(Vector2(0,10)))
	var remaining := boss.submerge_left
	boss.boon_time_scale = 0
	await _frames(10)
	_check("time stop freezes the breach warning and keeps the mark in place",boss.submerge_left == remaining and boss._breach_point == mark)
	boss.boon_time_scale = 1.0
	player.rotation.y = 0.0
	Input.action_press("move_right")
	before = player.health.health
	await _frames(4)
	player.dash.try_dash()
	await _frames(62)
	Input.action_release("move_right")
	await _frames(19)
	_check("breach lands once at the announced spot and misses a player outside it",
		boss.breaches_released == 1 and Vector2(boss.position.x,boss.position.z).is_equal_approx(Vector2(mark.x,mark.z)) and player.health.health == before)
	_check("a breach clears the red warning and restores shootable hitboxes",
		boss.tell == null and not boss.submerged and not boss.visual.submerged and boss._hitboxes.all(func(box: Hitbox): return box.collision_layer == CollisionLayers.HITBOXES))
	await _frames(39)
	player.recover_from_fall(Vector3(0,0.05,10))
	boss.start_submerge()
	await _frames(105)
	_check("standing in the red circle takes the breach damage exactly once",
		boss.breaches_released == 2 and player.health.health == before-SorrowMonolith.BREACH_DAMAGE and player.health.last_damage_context.get("tag") == &"sorrow_breach")
	await _frames(40)
	var ripples_before := realm.ripple_count
	boss.warnings_enabled = false
	boss.start_submerge()
	await _frames(27)
	_check("fear deprivation suppresses the red circle but leaves the breach armed",
		boss.submerged and boss.tell == null and boss._breach_point != Vector3.INF and realm.ripple_count == ripples_before)
	boss._finish_breach()
	boss.warnings_enabled = true
	boss.begin_move(SorrowMonolith.Move.RAIN)
	await _frames(70)
	# The finale casts once more, so the earlier rain must not leave the player
	# at zero and stall the boss on a dead target.
	player.health.health = player.health.max_health
	realm.clear_whirlpools()
	player.recover_from_fall(Vector3(0,0.05,10))
	boss.begin_move(SorrowMonolith.Move.VORTEX)
	await _frames(80)
	if not _require_funnel("boss death"):
		return
	var lethal_funnel: Vector4 = realm._whirlpools[0]
	player.recover_from_fall(realm.to_global(Vector3(lethal_funnel.x,0.05,lethal_funnel.y))+Vector3(1.0,0,0))
	await _frames(22)
	_check("the last vortex still holds the player before the kill",player.current_trapped)
	boss.health.apply_damage(5000,Hitbox.BodyPart.BODY,player,{"true_damage":true})
	await _frames(3)
	_check("boss death clears every whirlpool and frees the trapped player",realm.active_whirlpool_count() == 0 and not player.current_trapped)
	_check("real giant death emits one Sorrow realm event",defeats == 1)
	_check("defeat dries mirror water and shuts off rain",realm.deprived and not realm.water.visible and not realm.rain.emitting)
	await _frames(2)
	_check("death clears tell, waves, wails and unlanded rain projectiles",boss.tell == null and boss._owned.is_empty() and not get_children().any(func(n:Node):return n is Projectile or n is SorrowTide or n is SorrowCry))
	_check("death releases the choking and undertow effects on the player",not player.realm_effects.effects.has(boss.effect_key) and not player.realm_effects.effects.has(StringName("%s_undertow" % boss.effect_key)))
	_check("giant fractures into 56 physical cyan pieces",boss.visual.shatter.fragments.size() == 56)
	player.fragments.configure_deprivation([3])
	_check("post-boss ordinary buffering stays deprived",player.health.unbuffered and not player.fragments.has_shard(3))
	var shard := preload("res://zone/psyche_shard_pickup.tscn").instantiate() as PsycheShardPickup
	shard.realm = 3
	shard.position = player.position
	shard.setup(player)
	add_child(shard)
	await _frames(2)
	_check("physical Tenderness pickup enables independent 40 barrier",player.fragments.has_shard(3) and is_equal_approx(player.fragments.barrier,PsycheFragments.TENDERNESS_CAPACITY) and not is_instance_valid(shard))
	player.health.health = player.health.max_health
	before = player.health.health
	player.health.apply_damage(PsycheFragments.TENDERNESS_CAPACITY+20.0,Hitbox.BodyPart.BODY,null)
	_check("independent barrier absorbs 40 and actual overflow shatters HP",is_equal_approx(player.health.health,before-20) and player.fragments.barrier == 0)
	_check("pickup never restores ordinary buffering and real HP loss sounds brittle",player.health.unbuffered and player.fragments.brittle_hits > 0)
	await _frames(130)
	_check("giant physical shards fully clean up",not is_instance_valid(boss.visual.shatter))
	boss.health.apply_damage(5000,Hitbox.BodyPart.BODY,player)
	_check("duplicate damage cannot duplicate Sorrow completion",defeats == 1)
func _require_funnel(scenario: String) -> bool:
	var count := realm.active_whirlpool_count()
	_check("%s has a live funnel (count=%d, hp=%.1f, action=%d)" % [scenario,count,player.health.health,boss.action],count > 0)
	return count > 0

func _frames(count:int) -> void:
	for i in count:
		await get_tree().physics_frame
func _check(label:String,ok:bool) -> void:
	checks += 1
	failed += 0 if ok else 1
	print("%s %s" % ["PASS" if ok else "FAIL",label])
