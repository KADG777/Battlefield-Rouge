extends "res://tests/realm_player_effects_test.gd"
func _ready()->void:
	block(Vector3(0,-0.5,0),Vector3(30,1,30))
	player=preload("res://actors/player/player.tscn").instantiate()
	add_child(player)
	await frames(3)
	player.boons.equip(preload("res://buffs/resources/sorrow/sorrow_gun_needles.tres"))
	var effect:=player.boons.effect_for(preload("res://buffs/effects/sorrow_effect.gd")) as SorrowEffect
	# 悲伤不再延缓伤害（那条债务机制已经删掉），所以这一发是全额结算。
	player.health.shield_points = 0.0
	var hp_start := player.health.health
	player.health.apply_damage(40,Hitbox.BodyPart.BODY)
	check("ordinary burst lands in full now that deferral is gone",is_equal_approx(player.health.health,hp_start-40))
	player.fragments.configure_deprivation([3])
	await frames(3)
	check("losing a buffering core does not settle anything",is_equal_approx(player.health.health,hp_start-40))
	player.stats.set_modifier(&"test_reduction",{Stats.DAMAGE_TAKEN:{"mul":0.2}})
	player.health.shield_points=100
	player.boons.shield_amount=100
	player.health.damage_absorber=func(_amount):return 0.0
	player.health.invulnerable=true
	player.health.apply_damage(10,Hitbox.BodyPart.BODY,null,{"ignore_hurt_grace":true})
	check("ordinary mitigation, shield and timed immunity cannot buffer",is_equal_approx(player.health.health,50))
	check("ordinary shield cannot be activated",not player.shield.try_activate())
	check("new damage cannot create deferred debt",effect._traits.has_method("pending_damage") == false)
	# 伤害不再被拆成"当场一半 + 债务一半"，所以一次受击只产生一次脆裂反馈。
	check("unbuffered HP damage emits brittle glass feedback",player.fragments.brittle_hits>=1)
	check("tenderness activates separate 40 point barrier",player.fragments.acquire(3) and is_equal_approx(player.fragments.barrier,40))
	var before:=player.health.health
	player.health.apply_damage(70,Hitbox.BodyPart.BODY,null,{"ignore_hurt_grace":true})
	check("independent absorption handles exact overflow",is_equal_approx(before-player.health.health,30) and is_equal_approx(player.fragments.absorption_total,40))
	check("pickup does not restore ordinary defenses",player.health.unbuffered and player.health.shield_points==100 and player.boons.shield_amount==100)
	check("actual Health context accounts for independent absorption",is_equal_approx(player.health.last_damage_context.absorbed,40) and is_equal_approx(player.health.last_damage_context.dealt,30))
	await frames(300)
	check("barrier stays empty through the first five seconds",is_zero_approx(player.fragments.barrier))
	await frames(60)
	check("barrier respects six and a half second recovery delay",is_zero_approx(player.fragments.barrier))
	await frames(90)
	check("barrier recovers without healing lost HP",player.fragments.barrier>5 and player.fragments.barrier<7 and is_equal_approx(player.health.health,before-30))
	var barrier:=player.fragments.barrier
	get_tree().paused=true
	await get_tree().create_timer(0.2,true).timeout
	check("pause freezes fragment recharge",is_equal_approx(player.fragments.barrier,barrier))
	get_tree().paused=false
	player.fragments.barrier=PsycheFragments.TENDERNESS_CAPACITY
	player.health.apply_damage(1,Hitbox.BodyPart.BODY,null,{"environmental_fatal":true})
	check("abyss bypasses all independent defenses",player.health.is_dead())
	for child in get_children(): child.free()
	await get_tree().process_frame
	OS.delay_msec(250)
	await get_tree().process_frame
	print("ALL PASSED (%d checks)" % checks if failures==0 else "FAIL (%d)" % failures)
	get_tree().quit(0 if failures==0 else 1)
