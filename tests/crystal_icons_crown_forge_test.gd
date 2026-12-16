extends Node
## Automated headless regression test for:
## 1) All 24 3D-baked PBR PNG icons (8 core currency/stat + 16 Crown Dual-Mirror talents)
##    and 24 matching reusable .glb 3D models.
## 2) CrystalIconBadge helper, MindDustBadge 3D coin icon, and WeaponArmory graphical wallet.
## 3) Hades-style CrownForge single-side 8-row list, A/B flipping, graphical currency/cost pills,
##    and fixed Right Sacred Mirror Inspector with dormant opposite-side preview.

const FORGE_SCENE := preload("res://ui/meta_forge/crown_forge.tscn")
const ARMORY_SCENE := preload("res://ui/weapon_armory/weapon_armory.tscn")

var checks := 0
var failures := 0
var _temp_files: Array[String] = []


func _ready() -> void:
	_test_24_png_icons_and_glb_models()
	await _test_mind_dust_badge_3d_coin()
	await _test_crown_forge_graphical_redesign()
	await _test_weapon_armory_graphical_wallet()
	_cleanup()
	print("ALL PASSED (%d checks)" % checks if failures == 0 else "FAIL (%d/%d)" % [failures, checks])
	get_tree().quit(0 if failures == 0 else 1)


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
	print(("PASS " if passed else "FAIL ") + label)


func _test_24_png_icons_and_glb_models() -> void:
	var all_ids := CrystalIconBadge.all_icon_ids()
	_check("icon registry defines exactly 24 icons (8 core + 16 mirror)",
		CrystalIconBadge.CORE_ICON_IDS.size() == 8
		and CrystalIconBadge.MIRROR_ICON_IDS.size() == 16
		and all_ids.size() == 24)

	var valid_pngs := 0
	var valid_glbs := 0
	var valid_textures := 0

	for icon_id in all_ids:
		var png_abs := ProjectSettings.globalize_path(CrystalIconBadge.icon_path(icon_id))
		var glb_abs := ProjectSettings.globalize_path("res://assets/models/items/%s.glb" % icon_id)

		if FileAccess.file_exists(glb_abs):
			var gf := FileAccess.open(glb_abs, FileAccess.READ)
			if gf != null and gf.get_length() > 1024:
				valid_glbs += 1

		if FileAccess.file_exists(png_abs):
			var img := Image.load_from_file(png_abs)
			if img != null and not img.is_empty() and img.get_width() == 256 and img.get_height() == 256:
				var has_transparent := false
				var has_opaque := false
				var min_luma := 1.0
				var max_luma := 0.0
				for y in range(0, 256, 8):
					for x in range(0, 256, 8):
						var c := img.get_pixel(x, y)
						if c.a < 0.05:
							has_transparent = true
						elif c.a > 0.80:
							has_opaque = true
							var luma := c.get_luminance()
							min_luma = minf(min_luma, luma)
							max_luma = maxf(max_luma, luma)
				if has_transparent and has_opaque and (max_luma - min_luma) > 0.08:
					valid_pngs += 1

		var tex := CrystalIconBadge.icon_texture(icon_id)
		if tex != null and tex.get_width() == 256 and tex.get_height() == 256:
			valid_textures += 1

	_check("all 24 3D-baked PNG icons exist, 256x256, valid alpha & PBR shading contrast", valid_pngs == 24)
	_check("all 24 matching 3D .glb item/talent models exist and are non-empty", valid_glbs == 24)
	_check("CrystalIconBadge loads all 24 textures at runtime", valid_textures == 24)

	var cost_dual := CrystalIconBadge.make_cost_row(50, 1)
	var cost_single := CrystalIconBadge.make_cost_row(30, 0)
	_check("CrystalIconBadge cost row builds single and dual currency icon rows",
		cost_single.get_child_count() == 1 and cost_dual.get_child_count() == 2)
	cost_dual.free()
	cost_single.free()


func _test_mind_dust_badge_3d_coin() -> void:
	var badge := MindDustBadge.new()
	add_child(badge)
	await get_tree().process_frame
	_check("MindDustBadge loads 3D mind_dust.png coin texture",
		badge._coin_tex != null and badge._coin_tex.get_width() == 256)
	badge.queue_free()
	await get_tree().process_frame


func _test_crown_forge_graphical_redesign() -> void:
	var profile := "user://crown_forge_redesign_test_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	_temp_files.append(profile)
	var store := MetaProgressionStore.new()
	store.override_path = profile
	add_child(store)
	store.settle_run("redesign-budget", 1200, 8)

	var forge := FORGE_SCENE.instantiate() as CrownForge
	add_child(forge)
	forge.setup(store)
	await get_tree().process_frame
	await get_tree().process_frame

	# 1. Top graphical wallet & baseline stat pills
	_check("CrownForge graphical wallet pills show exact shards & anchors with 3D icons",
		(forge._will_pill.label as Label).text == "1200"
		and (forge._anchor_pill.label as Label).text == "8"
		and (forge._will_pill.icon as TextureRect).texture != null
		and (forge._anchor_pill.icon as TextureRect).texture != null)
	var base_dust := store.starting_mind_dust()
	_check("CrownForge top baseline stat pills render HP, Dust, Reroll, Door with 3D icons",
		(forge._hp_pill.label as Label).text == "100"
		and (forge._dust_pill.label as Label).text == "+%d" % base_dust
		and (forge._reroll_pill.label as Label).text == "0"
		and (forge._door_pill.label as Label).text == "0"
		and (forge._hp_pill.icon as TextureRect).texture != null
		and (forge._dust_pill.icon as TextureRect).texture != null
		and (forge._reroll_pill.icon as TextureRect).texture != null
		and (forge._door_pill.icon as TextureRect).texture != null)

	# 2. Left 8 single-side focus rows with 3D icons & graphical cost buttons
	var all_rows_have_icons := forge._rows.size() == 8 and forge._row_toggles.size() == 8
	for row_id in MetaProgressionStore.MIRROR_ROW_IDS:
		var row: Dictionary = forge._rows[row_id]
		var tex: Texture2D = (row["icon_slot"].icon as TextureRect).texture
		var btn_content: HBoxContainer = row["btn_content"]
		if tex == null or btn_content.get_child_count() == 0:
			all_rows_have_icons = false
	_check("all 8 single-side focus rows display 3D talent icons and graphical upgrade cost buttons",
		all_rows_have_icons)

	# 3. Right Sacred Mirror Inspector reflects hovered/selected row & dormant opposite side
	forge.select_row("r6")
	await get_tree().process_frame
	_check("selecting R6 updates right inspector to Order Ration A and previews dormant Renunciation B",
		forge.selected_row_id == "r6"
		and forge._detail_title.text == "秩序配给"
		and forge._dormant_title.text == "断舍离"
		and (forge._detail_icon_slot.icon as TextureRect).texture == CrystalIconBadge.mirror_icon_texture("order_ration")
		and (forge._dormant_icon_slot.icon as TextureRect).texture == CrystalIconBadge.mirror_icon_texture("renunciation"))

	# 4. Upgrading R2-A, R6-A, R8-A updates top graphical stat pills & deducts wallet
	forge.get_active_upgrade_button("r2").pressed.emit()
	forge.get_active_upgrade_button("r6").pressed.emit()
	forge.get_active_upgrade_button("r8").pressed.emit()
	await get_tree().process_frame
	_check("upgrading R2/R6/R8 updates graphical HP/Dust/Reroll pills and spends exact shards",
		(forge._hp_pill.label as Label).text == "110"
		and (forge._dust_pill.label as Label).text == "+%d" % (base_dust + 40)
		and (forge._reroll_pill.label as Label).text == "1"
		and (forge._will_pill.label as Label).text == str(1200 - 20 - 40 - 45))

	# 5. Dual-currency upgrade on R3-A (Defiance: 50 shards + 1 anchor)
	forge.select_row("r3")
	var anchors_before := store.reality_anchors
	forge.get_active_upgrade_button("r3").pressed.emit()
	await get_tree().process_frame
	_check("upgrading R3-A spends both will shards and reality anchors and updates anchor pill",
		store.mirror_rank("defiance") == 1
		and store.reality_anchors == anchors_before - 1
		and (forge._anchor_pill.label as Label).text == str(anchors_before - 1))

	# 6. Flipping R8 to B swaps row icon, updates inspector & dormant preview, triggers Pride banner,
	#    and upgrading R8-B updates door die pill while preserving R8-A rank independently
	(forge._row_toggles["r8"] as Button).pressed.emit()
	await get_tree().process_frame
	_check("flipping R8 to B switches row icon, inspector, dormant preview, and triggers Pride whisper",
		store.mirror_side("r8") == "B"
		and forge._rows["r8"]["active_node_id"] == "reroute_authority"
		and (forge._rows["r8"]["icon_slot"].icon as TextureRect).texture == CrystalIconBadge.mirror_icon_texture("reroute_authority")
		and forge._detail_title.text == "改道权柄"
		and forge._dormant_title.text == "重构决意"
		and forge._showing_pride_reaction
		and forge._pride_tag.text.contains("R8"))

	forge.get_active_upgrade_button("r8").pressed.emit()
	await get_tree().process_frame
	_check("upgrading R8-B updates Door Die pill and preserves R8-A rank independently",
		(forge._door_pill.label as Label).text == "1"
		and (forge._reroll_pill.label as Label).text == "0"
		and store.raw_mirror_rank("reroll") == 1
		and store.raw_mirror_rank("reroute_authority") == 1)

	# 7. Maxing R3-B (Stubborn Ember, max_rank=1) disables upgrade button and displays maxed badge
	(forge._row_toggles["r3"] as Button).pressed.emit()
	forge.get_active_upgrade_button("r3").pressed.emit()
	await get_tree().process_frame
	_check("maxing Stubborn Ember disables upgrade button and marks detail CTA disabled",
		store.raw_mirror_rank("stubborn_ember") == 1
		and forge.get_active_upgrade_button("r3").disabled
		and forge._detail_upgrade_btn.disabled)

	forge.close()
	store.queue_free()
	await get_tree().process_frame


func _test_weapon_armory_graphical_wallet() -> void:
	var profile := "user://armory_wallet_test_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	_temp_files.append(profile)
	var store := MetaProgressionStore.new()
	store.override_path = profile
	add_child(store)
	store.settle_run("armory-budget", 777, 5)

	var armory := ARMORY_SCENE.instantiate() as WeaponArmory
	add_child(armory)
	armory.setup(store)
	await get_tree().process_frame
	_check("WeaponArmory graphical wallet pills reflect shards and anchors",
		is_instance_valid(armory._wallet_will_label)
		and is_instance_valid(armory._wallet_anchor_label)
		and armory._wallet_will_label.text == "777"
		and armory._wallet_anchor_label.text == "5")
	armory.close()
	store.queue_free()
	await get_tree().process_frame


func _cleanup() -> void:
	for path in _temp_files:
		for suffix in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
