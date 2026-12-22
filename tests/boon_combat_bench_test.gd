extends Node
## Exercise every explicit sandbox preset through the production bench buttons.
var _failures := 0

func _ready() -> void:
	var bench := preload("res://tests/boon_combat_bench.tscn").instantiate()
	add_child(bench)
	bench.player.set_physics_process(false)
	await get_tree().physics_frame
	for preset in 13:
		bench._build.select(preset)
		bench._apply_build()
		await get_tree().physics_frame
		var manager: BoonManager = bench.player.boons
		if preset < 4:
			_check("preset %d installs three actual core slots" % preset, manager.slots[0].data != null and manager.slots[1].data != null and manager.slots[2].data != null)
			_check("family %d installs thirteen cards including PULSE" % preset, manager.all_equipped().size() == 13 and manager.slots[BoonData.Slot.PULSE].data != null)
		elif preset < 10:
			_check("preset %d installs three actual core slots" % preset, manager.slots[0].data != null and manager.slots[1].data != null and manager.slots[2].data != null)
			var dual: BoonData = manager.traits.back()
			var effect := manager.effect_for(preload("res://buffs/dual/dual_boon_manager.gd")) as DualBoonManager
			_check("dual preset %d meets real active-core requirements" % preset, dual.rarity == BoonData.Rarity.DUAL and effect != null and effect._active(dual.id))
		else:
			var pride_count := 0
			for card in manager.traits:
				if card.sin == BoonData.Sin.PRIDE:
					pride_count += 1
			var gun_ok := manager.slot_core_sin(BoonData.Slot.GUN) >= 0
			var dash_ok := manager.slot_core_sin(BoonData.Slot.DASH) >= 0
			_check("crown preset %d installs real sin cores with all 12 Pride link cards" % preset,
				pride_count == 12 and gun_ok and dash_ok and manager.has_sin_core(BoonData.Sin.FEAR))
			if preset == 12:
				_check("crown preset 12 also fills BLADE and PULSE cores",
					manager.slots[BoonData.Slot.BLADE].data != null and manager.slots[BoonData.Slot.PULSE].data != null)
		manager.clear()
		_check("preset clear restores unmodified fire rate", is_equal_approx(bench.player.stats.get_value(Stats.FIRE_RATE), 1.0))
	_check("three physical wall-slam targets registered", bench._sandbags.size() == 3 and bench.player.boons.enemies().size() >= 3)
	# 皇冠联律实测：preset 10（枪=暴怒 / 冲刺=恐惧）下，枪命中经「枪驰影随」借用冲刺槽心魔触发恐惧枪效果（恐慌），
	# 冲刺经「影掠枪鸣」借用枪槽心魔触发暴怒冲刺效果（撞角）。
	bench._build.select(10)
	bench._apply_build()
	await get_tree().physics_frame
	var crown_mgr: BoonManager = bench.player.boons
	var sandbag: Node3D = bench._sandbags[0]
	var fear_effect := crown_mgr.effect_for(FearEffect) as FearEffect
	var gun_dash: BoonData = crown_mgr.get_boon("pride_gun_dash")
	var dash_gun: BoonData = crown_mgr.get_boon("pride_dash_gun")
	var saved_gd := float(gun_dash.parameters.get("chance", 0.5))
	var saved_dg := float(dash_gun.parameters.get("chance", 0.5))
	gun_dash.parameters["chance"] = 1.0
	dash_gun.parameters["chance"] = 1.0
	crown_mgr.apply_damage(sandbag, 30.0, {"kind": &"gun", "proc_depth": 0, "damage_scaled": true, "position": sandbag.global_position + Vector3.UP, "direction": Vector3.FORWARD})
	await get_tree().process_frame
	_check("crown preset 10 gun hit borrows dash-slot Fear sin for Fear gun panic and logs it [%s]" % bench._last_link_text,
		fear_effect != null and fear_effect.has_panic(sandbag) and bench._link_count >= 1 and "恐惧系 · 枪械核心" in bench._last_link_text)
	sandbag.global_position = bench.player.global_position + Vector3(0.0, 0.0, -2.0)
	crown_mgr.dispatch(&"dash_started", {"source": bench.player, "position": bench.player.global_position, "origin": bench.player.global_position, "direction": Vector3(0, 0, -1), "duration": 0.2, "distance": 4.0})
	await get_tree().process_frame
	_check("crown preset 10 dash borrows gun-slot Wrath sin for Wrath dash ram and logs it [%s]" % bench._last_link_text,
		sandbag.get_node_or_null("SpiteStatus") != null and "暴怒系 · 冲刺核心" in bench._last_link_text)
	gun_dash.parameters["chance"] = saved_gd
	dash_gun.parameters["chance"] = saved_dg
	crown_mgr.clear()
	bench._build.select(5)
	bench._apply_build()
	var proof := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--proof="):
			proof = argument.trim_prefix("--proof=")
	if not proof.is_empty():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		for frame in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_check("native bench proof saved", get_viewport().get_texture().get_image().save_png(proof) == OK)
	bench.player.boons.clear()
	bench.queue_free()
	await get_tree().process_frame
	OS.delay_msec(250)
	await get_tree().process_frame
	print("BOON BENCH: %s (%d failed)" % ["ALL PASSED" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)

func _check(label: String, passed: bool) -> void:
	print(("PASS " if passed else "FAIL ") + label)
	if not passed:
		_failures += 1
