extends Node
## Acceptance suite for:
## 1) Blender 5.2 crystal orb / resonance fruit / shop artifact GLB & 2D PBR icons
## 2) Hades-style minimalist ShopPedestal (icon-only price, zero currency words, WYSIWYG boon_realm)
## 3) RealmHUD graphical coin shop prompt
## 4) PsycheShardPickup per-realm crystal orb switching & collection contract

const EXPECTED_ORBS := [
	"res://assets/models/orbs/orb_sloth.glb",
	"res://assets/models/orbs/orb_fear.glb",
	"res://assets/models/orbs/orb_wrath.glb",
	"res://assets/models/orbs/orb_sorrow.glb",
	"res://assets/models/orbs/orb_pride.glb",
	"res://assets/models/orbs/orb_resonance_fruit.glb",
	"res://assets/models/orbs/orb_hammer.glb",
	"res://assets/models/orbs/orb_vitality.glb",
	"res://assets/models/orbs/orb_heal.glb",
	"res://assets/models/items/door_die.glb",
]

const EXPECTED_ICONS := [
	"res://assets/ui/icons/orb_sloth.png",
	"res://assets/ui/icons/orb_fear.png",
	"res://assets/ui/icons/orb_wrath.png",
	"res://assets/ui/icons/orb_sorrow.png",
	"res://assets/ui/icons/orb_pride.png",
	"res://assets/ui/icons/orb_resonance_fruit.png",
	"res://assets/ui/icons/orb_hammer.png",
	"res://assets/ui/icons/orb_vitality.png",
	"res://assets/ui/icons/orb_heal.png",
]

var _passed := 0
var _failed := 0


func _check(label: String, condition: bool, detail := "") -> void:
	if condition:
		_passed += 1
		print("PASS: " + label)
	else:
		_failed += 1
		push_error("FAIL: " + label + ("" if detail.is_empty() else " — " + detail))


func _frames(count: int = 3) -> void:
	for _i in count:
		await get_tree().physics_frame
	await get_tree().process_frame


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	await get_tree().process_frame
	get_tree().current_scene = null

	_test_crystal_orb_assets_and_materials()
	_test_shop_offer_realms_and_minimal_signage()
	_test_shop_boon_realm_respects_god_pool_lock_and_depletion()
	await _test_shop_targeted_boon_purchase_and_hud_prompt()
	await _test_psyche_shard_pickup_four_realms()

	RunDirector.reset_run()
	print("SHOP CRYSTAL ORBS SUMMARY: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _test_crystal_orb_assets_and_materials() -> void:
	var all_glbs_ok := true
	var bad_glb := ""
	for path in EXPECTED_ORBS:
		var packed := load(path) as PackedScene
		if packed == null:
			all_glbs_ok = false
			bad_glb = path + " (null PackedScene)"
			break
		var inst := packed.instantiate() as Node3D
		if inst == null:
			all_glbs_ok = false
			bad_glb = path + " (null Node3D)"
			break
		var bounds := ShopPedestal._collect_mesh_bounds(inst, Transform3D.IDENTITY)
		var mat_info := _inspect_materials(inst)
		inst.free()
		if bounds.size.length() < 0.05 or int(mat_info["meshes"]) == 0 or int(mat_info["missing_mats"]) > 0:
			all_glbs_ok = false
			bad_glb = "%s size=%s meshes=%d missing=%d" % [path, bounds.size, mat_info["meshes"], mat_info["missing_mats"]]
			break
	_check("All 9 new crystal orb/fruit GLBs + door_die load with non-empty AABB and intact materials",
		all_glbs_ok, bad_glb)

	var all_icons_ok := true
	var bad_icon := ""
	for icon_path in EXPECTED_ICONS:
		var tex := load(icon_path) as Texture2D
		if tex == null or tex.get_width() != 256 or tex.get_height() != 256:
			all_icons_ok = false
			bad_icon = icon_path
			break
	_check("All 9 crystal orb/fruit 2D PBR icons load at 256x256", all_icons_ok, bad_icon)


func _inspect_materials(node: Node) -> Dictionary:
	var meshes := 0
	var missing_mats := 0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			meshes += 1
			for surf in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(surf)
				if mat == null:
					mat = mi.mesh.surface_get_material(surf)
				if mat == null:
					missing_mats += 1
	for child in node.get_children():
		var sub := _inspect_materials(child)
		meshes += int(sub["meshes"])
		missing_mats += int(sub["missing_mats"])
	return {"meshes": meshes, "missing_mats": missing_mats}


func _test_shop_offer_realms_and_minimal_signage() -> void:
	# Determinism and concrete boon_realm 0..3 coverage across seeds
	var seen_realms: Dictionary = {}
	var all_boons_concrete := true
	for s in range(10, 60):
		var offers_a := ShopPedestal.build_shop_offers(s, 0, s % 4, 2, null, {"pride_pool_available": false})
		var offers_b := ShopPedestal.build_shop_offers(s, 0, s % 4, 2, null, {"pride_pool_available": false})
		if int(offers_a[0]["boon_realm"]) != int(offers_b[0]["boon_realm"]):
			all_boons_concrete = false
		var r := int(offers_a[0].get("boon_realm", -1))
		if r < 0 or r > 3:
			all_boons_concrete = false
		else:
			seen_realms[r] = true
	_check("Shop BOON offers deterministically assign concrete boon_realm (0..3) across all 4 sins",
		all_boons_concrete and seen_realms.size() == 4, "seen=%s" % [seen_realms.keys()])

	# Intuitive item titles & icon-only 3D price badge with zero text clutter
	var expected_titles := {
		ShopPedestal.ItemKind.PRIDE_EDICT: "傲慢祝福",
		ShopPedestal.ItemKind.RESONANCE: "强化果实",
		ShopPedestal.ItemKind.HAMMER: "重铸锤",
		ShopPedestal.ItemKind.VITALITY: "生命上限 +25",
		ShopPedestal.ItemKind.HEAL: "恢复 40% 生命",
		ShopPedestal.ItemKind.REROLL: "重抽骰子 +1",
	}
	var titles_ok := true
	for kind in expected_titles:
		var offer := ShopPedestal.make_offer(0, kind)
		if str(offer["title"]) != str(expected_titles[kind]):
			titles_ok = false
	for r in 4:
		var boffer := ShopPedestal.make_offer(0, ShopPedestal.ItemKind.BOON, 1.0, r)
		var expect_sin_title: String = ["怠惰祝福", "恐惧祝福", "愤怒祝福", "悲伤祝福"][r]
		if str(boffer["title"]) != expect_sin_title:
			titles_ok = false
	_check("All shop item names use concise intuitive Hades-style naming", titles_ok)

	# Verify 3D pedestal visual badge: Sprite3D coin icon + pure numeric price, zero currency words
	var ped := ShopPedestal.new()
	ped.configure(ShopPedestal.make_offer(0, ShopPedestal.ItemKind.RESONANCE))
	add_child(ped)
	ped.update_proximity(Vector3(0.0, 0.0, 20.0), 200, false)
	var far_text := ped.label_3d.text
	var far_has_icon := is_instance_valid(ped.currency_icon) and ped.currency_icon.visible and ped.currency_icon.texture != null
	ped.update_proximity(Vector3(0.0, 0.0, 1.5), 200, true)
	var focus_text := ped.label_3d.text
	ped.update_proximity(Vector3(0.0, 0.0, 1.5), 40, true)
	var poor_text := ped.label_3d.text
	var poor_red := ped.label_3d.modulate.r > ped.label_3d.modulate.g + 0.25
	ped.mark_sold_out()
	var sold_text := ped.label_3d.text
	var sold_icon_hidden := not ped.currency_icon.visible
	var relic_path := ped.relic_model_path()
	ped.queue_free()

	_check("ShopPedestal renders Resonance Fruit GLB and pure icon+number badge with zero currency/category text",
		relic_path == "res://assets/models/orbs/orb_resonance_fruit.glb"
		and far_has_icon
		and far_text == "100"
		and focus_text == "100"
		and poor_text == "100"
		and poor_red
		and not far_text.contains("思绪尘")
		and not far_text.contains("【")
		and not poor_text.contains("不足")
		and sold_text == "已售罄"
		and sold_icon_hidden,
		"far=%s focus=%s poor=%s sold=%s relic=%s" % [far_text, focus_text, poor_text, sold_text, relic_path])


func _test_shop_boon_realm_respects_god_pool_lock_and_depletion() -> void:
	# Repro A: 3-god pool locked (Sloth GUN + Fear DASH + Wrath BLADE) -> shop never offers Sorrow (3)
	var player := preload("res://actors/player/player.tscn").instantiate() as Player
	add_child(player)
	var locked_mgr := player.boons
	locked_mgr.equip(load("res://buffs/resources/sloth/sloth_gun_pulse.tres") as BoonData)
	locked_mgr.equip(load("res://buffs/resources/fear/tremor_decoy.tres") as BoonData)
	locked_mgr.equip(load("res://buffs/resources/wrath/wrath_blade_sweep.tres") as BoonData)
	var excluded_seen := false
	for s in range(1, 60):
		var shelf := ShopPedestal.build_shop_offers(s, 1, 3, 2, locked_mgr, {"pride_pool_available": false})
		if int(shelf[0]["boon_realm"]) == 3:
			excluded_seen = true
			break
	_check("God-pool lock (3 sins owned) excludes 4th sin from shop BOON offers",
		BoonOffers.is_god_pool_locked(locked_mgr) and not excluded_seen)

	# Repro B: 4 core slots filled (Sloth GUN + Fear BLADE/DASH/PULSE) and all Sloth traits + Sloth/Fear duals depleted -> shop avoids Sloth (0)
	player.boons.clear()
	var depleted_mgr := player.boons
	depleted_mgr.equip(load("res://buffs/resources/sloth/sloth_gun_pulse.tres") as BoonData)
	depleted_mgr.equip(load("res://buffs/resources/fear/flash_backstab.tres") as BoonData)
	depleted_mgr.equip(load("res://buffs/resources/fear/tremor_decoy.tres") as BoonData)
	depleted_mgr.equip(load("res://buffs/resources/fear/fear_pulse.tres") as BoonData)
	for card in BoonCatalog.all():
		if card == null or card.core:
			continue
		if card.sin == 0 or (card.rarity == BoonData.Rarity.DUAL and card.required_sins.has(0)):
			depleted_mgr.equip(card)
	var depleted_sloth_seen := false
	for s in range(1, 40):
		var shelf := ShopPedestal.build_shop_offers(s, 2, 0, 2, depleted_mgr, {"pride_pool_available": false})
		if int(shelf[0]["boon_realm"]) != 1:
			depleted_sloth_seen = true
			break
	_check("Full core slots with depleted Sloth pool skips Sloth and offers Fear only",
		BoonOffers.all_core_slots_filled(depleted_mgr) and not depleted_sloth_seen)

	# Shop reroll avoids repeating the exact same boon_realm when alternatives exist
	var reroll_changed := true
	for s in range(1, 20):
		var before := ShopPedestal.build_shop_offers(s, 0, 0, 2, null, {"pride_pool_available": false, "reroll_count": 0})
		var after := ShopPedestal.build_shop_offers(s, 0, 0, 2, null, {"pride_pool_available": false, "reroll_count": 1})
		if int(before[0]["boon_realm"]) == int(after[0]["boon_realm"]):
			reroll_changed = false
			break
	_check("Shop reroll cycles BOON pedestal to a different sin crystal orb", reroll_changed)
	player.queue_free()


func _test_shop_targeted_boon_purchase_and_hud_prompt() -> void:
	RunDirector.reset_run()
	RunDirector.add_mind_dust(400)

	var stage := preload("res://maps/realms/sloth_rest.tscn").instantiate() as RealmStage
	stage.rest_room = false
	stage.shop_room = true
	stage.room_type = RunDirector.ROOM_TYPE_SHOP
	stage.room_index = 2
	stage.run_seed = 90901
	stage.shop_offer_options = {
		"override_offers": [
			{"item_kind": ShopPedestal.ItemKind.BOON, "boon_realm": 1}, # Fear crystal orb
			{"item_kind": ShopPedestal.ItemKind.RESONANCE},
			{"item_kind": ShopPedestal.ItemKind.BOON, "boon_realm": 2}, # Wrath crystal orb
		],
	}
	var fear_gun := preload("res://buffs/resources/fear/gaze_pierce.tres")
	stage.configure_run(0, [], [], 100.0, [fear_gun])
	add_child(stage)
	await _frames(4)

	var fear_ped := stage.shop_pedestals[0]
	var fruit_ped := stage.shop_pedestals[1]
	var wrath_ped := stage.shop_pedestals[2]
	_check("Shop pedestals mount distinct per-sin orb and resonance fruit GLBs",
		fear_ped.boon_realm == 1
		and fear_ped.relic_model_path() == "res://assets/models/orbs/orb_fear.glb"
		and fruit_ped.relic_model_path() == "res://assets/models/orbs/orb_resonance_fruit.glb"
		and wrath_ped.boon_realm == 2
		and wrath_ped.relic_model_path() == "res://assets/models/orbs/orb_wrath.glb")

	# Move player next to Fear pedestal and verify graphical HUD shop prompt (icon + number, zero currency words)
	stage.player.position = fear_ped.global_position + Vector3(0.0, 0.1, 1.8)
	await _frames(3)
	var hud := stage.hud
	var prompt_ok := is_instance_valid(hud._shop_hint_panel) \
		and hud._shop_hint_panel.visible \
		and not hud._exit_hint.visible \
		and hud._shop_hint_coin.texture != null \
		and hud._shop_hint_price.text == "150" \
		and hud._shop_hint_action.text.contains("恐惧祝福") \
		and not hud._shop_hint_action.text.contains("思绪尘")
	_check("Focused pedestal shows concise graphical coin HUD prompt without currency text", prompt_ok,
		"vis=%s action=%s price=%s" % [hud._shop_hint_panel.visible, hud._shop_hint_action.text, hud._shop_hint_price.text])

	# Purchase Fear pedestal -> BoonPicker must offer Fear (sin == 1) cards!
	var bought := stage.request_shop_purchase()
	await _frames(3)
	var offered: Array = stage.selection._offered if is_instance_valid(stage.selection) else []
	var all_fear := not offered.is_empty()
	for card in offered:
		if card == null or int(card.sin) != 1:
			all_fear = false
	_check("Buying Fear crystal orb pedestal opens targeted Fear (sin=1) BoonPicker",
		bought and is_instance_valid(stage.selection) and all_fear,
		"offered_count=%d" % offered.size())
	var core_index := offered.find_custom(func(card): return card.core and card.slot != fear_gun.slot)
	_check("Fear shop gift offers another core after the gun", core_index >= 0)
	if is_instance_valid(stage.selection) and not offered.is_empty():
		var chosen: BoonData = offered[maxi(0, core_index)]
		stage.selection._choose(chosen)
		await _frames(2)
		_check("shop purchase keeps the original gun and equips the second core",
			stage.player.boons.has(fear_gun.id) and stage.player.boons.has(chosen.id))

	# Purchase Wrath pedestal -> BoonPicker must offer Wrath (sin == 2) cards!
	var bought_wrath := stage.purchase_shop_pedestal(2)
	await _frames(3)
	var wrath_offered: Array = stage.selection._offered if is_instance_valid(stage.selection) else []
	var all_wrath := not wrath_offered.is_empty()
	for card in wrath_offered:
		if card == null or int(card.sin) != 2:
			all_wrath = false
	_check("Buying Wrath crystal orb pedestal opens targeted Wrath (sin=2) BoonPicker",
		bought_wrath and is_instance_valid(stage.selection) and all_wrath,
		"offered_count=%d" % wrath_offered.size())
	if is_instance_valid(stage.selection) and not wrath_offered.is_empty():
		var pick_card: BoonData = wrath_offered[0]
		for candidate in wrath_offered:
			if candidate != null and (not candidate.core or stage.player.boons.slots[candidate.slot].data == null):
				pick_card = candidate
				break
		stage.selection._choose(pick_card)
		if is_instance_valid(stage.selection) and stage.selection.has_method("confirm_replacement"):
			stage.selection.confirm_replacement(true)
		await _frames(2)

	stage.queue_free()
	await _frames(2)


func _test_psyche_shard_pickup_four_realms() -> void:
	var pickup := preload("res://zone/psyche_shard_pickup.tscn").instantiate() as PsycheShardPickup
	add_child(pickup)
	await _frames(2)
	var expected_paths := [
		"res://assets/models/orbs/orb_sloth.glb",
		"res://assets/models/orbs/orb_fear.glb",
		"res://assets/models/orbs/orb_wrath.glb",
		"res://assets/models/orbs/orb_sorrow.glb",
	]
	var realms_ok := true
	var detail := ""
	for r in 4:
		pickup.realm = r
		await _frames(1)
		var got_path := pickup.orb_model_path()
		var has_model := pickup._orb_pivot.get_child_count() > 0
		if got_path != expected_paths[r] or not has_model:
			realms_ok = false
			detail = "realm=%d got=%s children=%d" % [r, got_path, pickup._orb_pivot.get_child_count()]
			break
	var hover_ok := absf(pickup._visual_root.position.y - 0.92) <= 0.12
	pickup.queue_free()
	await _frames(1)
	_check("PsycheShardPickup swaps all 4 realm crystal orb GLBs and preserves hover height",
		realms_ok and hover_ok, detail)
