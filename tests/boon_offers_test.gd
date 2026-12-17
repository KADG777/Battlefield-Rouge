extends Node3D
## Catalog completeness, seeded draw boundaries, and real zone reroll economy.
var _failures := 0
var _elapsed := 0.0

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > 60.0:
		push_error("Boon offer test timed out")
		get_tree().quit(1)

func _ready() -> void:
	await get_tree().process_frame
	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	var manager := player.boons
	var cards := BoonCatalog.all()
	_check("catalog has 52 family cards, 6 duals and 12 pride edicts", cards.size() == 70)
	var ids: Dictionary = {}
	var family_counts := [0, 0, 0, 0]
	var duals := 0
	var pride_count := 0
	for card in cards:
		_check("unique authored card " + card.id, not ids.has(card.id) and not card.name.is_empty() and not card.description.is_empty())
		ids[card.id] = true
		if card.rarity == BoonData.Rarity.DUAL:
			duals += 1
		elif card.sin == BoonData.Sin.PRIDE:
			pride_count += 1
		else:
			family_counts[card.sin] += 1
	_check("each family has thirteen cards plus 6 duals and 12 pride", family_counts == [13, 13, 13, 13] and duals == 6 and pride_count == 12)
	var rng := RandomNumberGenerator.new()
	rng.seed = 124
	var opening := BoonOffers.pick(manager, rng, 3, -1, [], true)
	var opening_slots: Array[int] = []
	for card in opening:
		if card.core and BoonData.CORE_SLOTS.has(card.slot) and not opening_slots.has(card.slot):
			opening_slots.append(card.slot)
	_check("entry offers three distinct core slots from one realm", opening.size() == 3 and opening_slots.size() == 3 and opening[0].sin == opening[1].sin and opening[1].sin == opening[2].sin)
	var changed := BoonOffers.pick(manager, rng, 3, -1, opening, true)
	_check("entry reroll produces alternatives", changed.size() == 3 and not changed.any(func(card): return opening.has(card)))
	rng.seed = 124
	_check("same seed reproduces authored choices", opening == BoonOffers.pick(manager, rng, 3, -1, [], true))
	seed(99124)
	var expected_global := randi()
	seed(99124)
	BoonOffers.pick(manager, rng)
	_check("offer inspection preserves combat RNG", randi() == expected_global)
	_check("no draw for zero count", BoonOffers.pick(manager, rng, 0).is_empty())
	for sin_type in 4:
		var offered := BoonOffers.pick(manager, rng, 3, sin_type)
		_check("door %d gives matching, eligible and unique cards" % sin_type,
			offered.size() == 3 and offered.all(func(card): return card.sin == sin_type and manager.can_equip(card))
			and offered[0] != offered[1] and offered[0] != offered[2] and offered[1] != offered[2])
	# 天赋球颜色锁定心魔：同色初始三选一与重抽都只能出该系核心卡，重抽还要换出新卡。
	for sin_type in 4:
		var starter_rng := RandomNumberGenerator.new()
		starter_rng.seed = 500 + sin_type
		var starter := BoonOffers.pick(manager, starter_rng, 3, sin_type, [], true)
		var starter_slots: Array[int] = []
		var starter_ok := starter.size() == 3
		for card in starter:
			starter_ok = starter_ok and card.core and card.sin == sin_type and not starter_slots.has(card.slot)
			starter_slots.append(card.slot)
		var rerolled := BoonOffers.pick(manager, starter_rng, 3, sin_type, starter, true)
		var reroll_ok := rerolled.size() == 3
		var reroll_new := false
		for card in rerolled:
			reroll_ok = reroll_ok and card.core and card.sin == sin_type
			if not starter.has(card):
				reroll_new = true
		_check("colored starter %d offers three cores of that sin" % sin_type, starter_ok)
		_check("colored starter %d reroll stays in the same sin and shows the omitted core" % sin_type,
			reroll_ok and reroll_new)
	manager.equip(opening[0])
	for i in 20:
		_check("owned cards and missing prerequisites excluded", BoonOffers.pick(manager, rng).all(func(card): return manager.can_equip(card) and card.id != opening[0].id))
	_test_same_realm_slots(manager)
	player.queue_free()
	await get_tree().process_frame
	RunState.clear_fixture()
	RunState.start_new_run()
	RunState.run_seed = 124
	var zone := load(RunState.zone_scene()).instantiate() as Node
	get_tree().root.add_child(zone)
	var director := zone.get_node("ZoneDirector") as ZoneDirector
	var picker := director.selection as BoonPicker
	_check("production entry uses new paused picker", picker != null and get_tree().paused and picker._offered.size() == 3)
	await _proof("05-production-entry.png")
	var first_ids: Array[BoonData] = picker._offered.duplicate()
	picker._request_reroll()
	_check("zone spends exactly one reroll and refreshes cards", RunState.boon_rerolls == 1 and picker._charges == 1 and picker._offered != first_ids)
	picker._request_reroll()
	picker._request_reroll()
	_check("zone allowance cannot underflow", RunState.boon_rerolls == 0 and picker._reroll.disabled)
	picker._choose(picker._offered[0])
	# Native builds finish the close animation before emitting chosen.
	await picker.tree_exited
	_check("acceptance persists and starts combat", RunState.boons.size() == 1 and RunState.selection_history.size() == 1 and not get_tree().paused)
	var stored_id: String = RunState.boons[0].id
	director._spawn_pedestal()
	_check("production reward creates matching portal and sigil", director.reward_marker != null and director.reward_marker.show_frame and director.reward_marker.reward == director.reward_sin)
	var camera := director._player.weapon.camera
	camera.global_position = director.reward_marker.global_position + Vector3(0, -0.5, 6)
	camera.look_at(director.reward_marker.global_position + Vector3(0, -0.6, 0))
	await _proof("06-production-door.png")
	zone.queue_free()
	await get_tree().process_frame
	_check("scene exit preserves current loadout", RunState.boons.size() == 1 and RunState.boons[0].id == stored_id)
	RunState.start_new_run()
	_check("new run restores reroll allowance and clears loadout", RunState.boon_rerolls == 2 and RunState.boons.is_empty())
	await _test_last_open_slot()
	await get_tree().process_frame
	OS.delay_msec(250)
	await get_tree().process_frame
	print("BOON OFFERS: %s (%d failed)" % ["ALL PASSED" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)

func _test_same_realm_slots(manager: BoonManager) -> void:
	var rng := RandomNumberGenerator.new()
	for minimum in [BoonData.Rarity.COMMON, BoonData.Rarity.RARE]:
		var epic_mult := 2 if minimum == BoonData.Rarity.RARE else 1
		var hands := 0
		var missing := 0
		var stale_rerolls := 0
		var invalid := 0
		var covered := 0
		for held in BoonCatalog.all():
			if not held.core or not BoonData.is_core_sin(held.sin):
				continue
			manager.clear()
			manager.equip(held)
			var seen_slots := {}
			for n in 32:
				rng.seed = 48200 + n
				var count := 2 + n % 2
				var hand: Array[BoonData] = []
				var previous_slots := {}
				for _attempt in 2:
					hand = BoonOffers.pick(manager, rng, count, held.sin, hand, false, minimum, epic_mult)
					var ids := {}
					var slots := {}
					for card in hand:
						if card.sin != held.sin or not manager.can_equip(card) or card.rarity < minimum:
							invalid += 1
						ids[card.id] = true
						if card.core and manager.slots[card.slot].data == null:
							slots[card.slot] = true
							seen_slots[card.slot] = true
					hands += 1
					if hand.size() != count or ids.size() != count:
						invalid += 1
					if slots.is_empty():
						missing += 1
					elif previous_slots.size() < 3 and previous_slots.has_all(slots.keys()):
						stale_rerolls += 1
					previous_slots = slots
			covered += seen_slots.size()
		_check("same realm floor %d: %d/%d hands missing open core, %d invalid, %d/48 slot pairs" % [
			minimum, missing, hands, invalid, covered], missing == 0 and invalid == 0 and covered == 48)
		_check("floor %d: rerolls show a new open slot when available" % minimum, stale_rerolls == 0)

func _test_last_open_slot() -> void:
	var gun := preload("res://buffs/resources/fear/gaze_pierce.tres")
	var blade := preload("res://buffs/resources/wrath/wrath_blade_sweep.tres")
	var dash := preload("res://buffs/resources/sloth/sloth_dash_ripple.tres")
	var pulse := preload("res://buffs/resources/fear/fear_pulse.tres")
	var stage := preload("res://maps/realms/fear_1.tscn").instantiate() as RealmStage
	stage.campaign = true
	stage.room_index = RunDirector.ROOM_BRANCH
	stage.room_type = RunDirector.ROOM_TYPE_MINIBOSS
	stage.is_miniboss = true
	stage.room_reward = DoorRewardMarker.Reward.FEAR
	stage.run_seed = 482
	stage.configure_run(0, [], [], 100.0, [gun, blade, dash])
	add_child(stage)
	await get_tree().process_frame
	stage._fulfill_room_reward()
	var picker := stage.selection as BoonPicker
	var manager := stage.player.boons
	_check("three realms equipped: elite Fear gift includes the last open Pulse slot",
		is_instance_valid(picker) and picker._offered.any(func(card): return card.id == pulse.id))
	if is_instance_valid(picker):
		await _proof("07-fear-elite.png")
		picker._request_reroll()
		var offered: BoonData
		for card in picker._offered:
			if card.id == pulse.id:
				offered = card
		_check("reroll retains the only open core at Rare+ without changing the catalog",
			offered != null and offered.rarity >= BoonData.Rarity.RARE and pulse.rarity == BoonData.Rarity.COMMON)
		await _proof("08-fear-reroll.png")
		if offered != null:
			picker._choose(offered)
			await picker.tree_exited
			_check("choosing Pulse keeps all three equipped cores and fills the fourth slot",
				stage.exit_ready and manager.has(gun.id) and manager.has(blade.id) and manager.has(dash.id) and manager.has(pulse.id))
		else:
			picker.dismiss_for_transition()
	stage.queue_free()
	await get_tree().process_frame

func _check(label: String, passed: bool) -> void:
	print(("PASS " if passed else "FAIL ") + label)
	if not passed:
		_failures += 1

func _proof(filename: String) -> void:
	var directory := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--proof-dir="):
			directory = argument.trim_prefix("--proof-dir=")
	if directory.is_empty():
		return
	var paused := get_tree().paused
	get_tree().paused = true
	for frame in 45:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_check("native production proof " + filename, get_viewport().get_texture().get_image().save_png(directory.path_join(filename)) == OK)
	get_tree().paused = paused
