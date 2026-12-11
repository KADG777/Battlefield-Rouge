extends Node3D
## Headless verification for default Base Mind Pulse (C-key with 0 boons):
## - 32 damage, 4.5m radius, 7.5s cooldown (scaled by PULSE_COOLDOWN_SCALE), light knockback/stagger
## - Anti-plastic ShaderMaterial VFX + BoonVfxStyle.surface_y() water lift
## - Hades minimal HUD cooldown cell (hidden when ready, visible when cooling)
## - Slot.PULSE stays empty before picking a PULSE boon so BoonOffers still draws 4-realm PULSE cards
## - Seamless in-place upgrade to 4-realm PULSE core boon without double-triggering
## - Blocked by Rift curse stagnant_pulse

const PLAYER_SCENE := preload("res://actors/player/player.tscn")
const ENEMY_SCENE := preload("res://actors/enemy/enemy.tscn")
const WRATH_PULSE := preload("res://buffs/resources/wrath/wrath_pulse.tres")
const SORROW_PULSE := preload("res://buffs/resources/sorrow/sorrow_pulse.tres")
const SLOTH_PULSE := preload("res://buffs/resources/sloth/sloth_pulse.tres")

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s%s" % [label, "" if detail.is_empty() else " -- " + detail])


func _step(frames: int) -> void:
	for _i in frames:
		await get_tree().physics_frame


func _build_floor() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = CollisionLayers.WORLD
	floor_body.collision_mask = CollisionLayers.WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	cs.shape = box
	cs.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(cs)
	add_child(floor_body)


func _spawn_enemy(pos: Vector3, max_hp := 200.0) -> Enemy:
	var enemy := ENEMY_SCENE.instantiate() as Enemy
	enemy.position = pos
	add_child(enemy)
	enemy.health.max_health = max_hp
	enemy.health.health = max_hp
	enemy.health.shield_points = 0.0
	enemy.health.max_shield = 0.0
	return enemy


func _count_base_vfx(root: Node) -> int:
	var count := 0
	for child in root.get_children():
		if child is BaseMindPulseVfx and not child.is_queued_for_deletion():
			count += 1
	return count


func _ready() -> void:
	get_tree().create_timer(30.0).timeout.connect(func() -> void:
		push_error("BaseMindPulseTest timed out")
		get_tree().quit(2)
	)
	_build_floor()

	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	await _step(3)
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.set_physics_process(false)
	var boons := player.boons
	boons.clear()

	# Setup minimal bottom-left HUD tray (same factory used by RealmHud).
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var tray := AbilityStatusTray.create_above_vitals(28.0, 600.0, 320.0, true)
	canvas.add_child(tray)
	tray.setup(player)
	var pulse_slot := tray.get_node("PulseSlot") as AbilitySlot

	# 1. Run-start state with 0 boons: Slot.PULSE empty, Base Mind Pulse ready, HUD collapsed.
	_check("0-boon start keeps Slot.PULSE empty and has_pulse_boon() false",
		not boons.has_pulse_boon()
		and boons.pulse_card() == null
		and boons.slots[BoonData.Slot.PULSE].data == null)
	_check("0-boon start allows casting Base Mind Pulse with 7.5s base cooldown",
		boons.can_cast_pulse()
		and is_equal_approx(boons.pulse_cooldown_max(), BoonManager.BASE_PULSE_COOLDOWN))
	tray.advance_all(0.0)
	_check("Idle Base Mind Pulse stays hidden (HIDDEN_IDLE) and tray stays collapsed",
		pulse_slot.pulse_mode
		and not pulse_slot.locked
		and pulse_slot.display_state == AbilitySlot.DisplayState.HIDDEN_IDLE
		and not pulse_slot.visible
		and not tray.visible)

	# 2. Spawn close (2.4m), edge (4.2m), out-of-range (5.3m), and Sloth bastion enemy (2.8m).
	var close_enemy := _spawn_enemy(Vector3(0.0, 0.05, -2.4), 200.0)
	var edge_enemy := _spawn_enemy(Vector3(4.2, 0.05, 0.0), 200.0)
	var far_enemy := _spawn_enemy(Vector3(0.0, 0.05, -5.3), 200.0)
	var sloth_enemy := _spawn_enemy(Vector3(-2.6, 0.05, 0.0), 200.0)
	sloth_enemy.enemy_realm = &"sloth"
	sloth_enemy.bastion_armor_reduction = 0.55
	await _step(2)
	var close_z_before := close_enemy.global_position.z

	var cast_events: Array[Dictionary] = []
	boons.pulse_casted.connect(func(card: BoonData, ctx: Dictionary) -> void:
		cast_events.append({"card": card, "ctx": ctx})
	)

	var cast_ok := player.combat_traits.try_activate_c_slot()
	_check("Pressing C with 0 boons casts Base Mind Pulse and enters 7.5s cooldown",
		cast_ok
		and cast_events.size() == 1
		and cast_events[0].card == null
		and bool(cast_events[0].ctx.get("base_pulse", false))
		and is_equal_approx(boons.pulse_cooldown_duration, 7.5)
		and boons.pulse_cooldown_remaining > 7.3)
	_check("Second C press during cooldown is rejected", not player.combat_traits.try_activate_c_slot())

	# Verify exact 32 damage within 4.5m and 0 damage outside 4.5m.
	_check("Base Mind Pulse deals exact 32 damage to close (2.4m) and edge (4.2m) enemies",
		is_equal_approx(200.0 - close_enemy.health.health, 32.0)
		and is_equal_approx(200.0 - edge_enemy.health.health, 32.0),
		"close_dmg=%.2f edge_dmg=%.2f" % [200.0 - close_enemy.health.health, 200.0 - edge_enemy.health.health])
	_check("Base Mind Pulse does not hit enemies outside 4.5m radius (5.3m)",
		is_equal_approx(far_enemy.health.health, 200.0),
		"far_hp=%.2f" % far_enemy.health.health)
	_check("Base Mind Pulse applies light knockback & stagger without stripping Sloth bastion armor",
		close_enemy._impact_left > 0.15
		and sloth_enemy.bastion_armor_reduction > 0.5,
		"impact=%.2f bastion=%.2f" % [close_enemy._impact_left, sloth_enemy.bastion_armor_reduction])

	await _step(8)
	_check("Knockback shoves close enemy outward away from player",
		close_enemy.global_position.z < close_z_before - 0.15,
		"z_before=%.2f z_after=%.2f" % [close_z_before, close_enemy.global_position.z])

	# Verify anti-plastic ShaderMaterial VFX (zero UNSHADED StandardMaterial3D fallback).
	var vfx_node := cast_events[0].ctx.get("vfx_node") as BaseMindPulseVfx
	var shader_meshes := 0
	var unshaded_std_meshes := 0
	if is_instance_valid(vfx_node):
		for child in vfx_node.get_children():
			if child is MeshInstance3D:
				var mi := child as MeshInstance3D
				if mi.material_override is ShaderMaterial:
					shader_meshes += 1
				elif mi.material_override is StandardMaterial3D \
						and (mi.material_override as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
					unshaded_std_meshes += 1
	_check("Base Mind Pulse VFX uses ShaderMaterial layers (zero UNSHADED primitive fallback)",
		is_instance_valid(vfx_node) and shader_meshes >= 3 and unshaded_std_meshes == 0,
		"shader_meshes=%d unshaded_std=%d" % [shader_meshes, unshaded_std_meshes])

	# Verify HUD cooldown micro-cell surfaces while cooling and hides when finished.
	tray.advance_all(0.0)
	_check("Cooling Base Mind Pulse surfaces bottom-left HUD cell with cooldown progress",
		pulse_slot.display_state == AbilitySlot.DisplayState.COOLING
		and pulse_slot.visible
		and tray.visible
		and pulse_slot.cooldown_seconds > 6.5
		and pulse_slot.cooldown_fraction > 0.85)
	boons.pulse_cooldown_remaining = 0.0
	tray.advance_all(0.0)
	_check("Base Mind Pulse HUD cell collapses back to hidden once cooldown finishes",
		pulse_slot.display_state == AbilitySlot.DisplayState.HIDDEN_IDLE
		and not pulse_slot.visible
		and not tray.visible)

	# 3. Water-surface lift check via BoonVfxStyle.surface_y().
	var water_holder := Node3D.new()
	water_holder.name = "WaterTestParent"
	var fake_geo := Node3D.new()
	fake_geo.name = "Geometry"
	var stub_script := GDScript.new()
	stub_script.source_code = "extends Node3D\nvar water_level := 0.65\nvar deprived := false\n"
	stub_script.reload()
	fake_geo.set_script(stub_script)
	water_holder.add_child(fake_geo)
	add_child(water_holder)
	var lifted_vfx := BaseMindPulseVfx.spawn(water_holder, Vector3(0.0, 0.10, 0.0), 4.5, false)
	_check("Base Mind Pulse VFX lifts cleanly above Sorrow water_level via BoonVfxStyle.surface_y()",
		is_instance_valid(lifted_vfx) and lifted_vfx.global_position.y >= 0.69,
		"y=%.3f" % (lifted_vfx.global_position.y if is_instance_valid(lifted_vfx) else -1.0))
	if is_instance_valid(lifted_vfx):
		lifted_vfx.queue_free()
	water_holder.queue_free()

	# 4. PULSE_COOLDOWN_SCALE applies to Base Mind Pulse.
	player.stats.set_modifier(&"test_base_pulse_cd", {Stats.PULSE_COOLDOWN_SCALE: {"mul": 0.78}})
	boons.pulse_cooldown_remaining = 0.0
	var scaled_cast := player.combat_traits.try_activate_c_slot()
	_check("PULSE_COOLDOWN_SCALE scales Base Mind Pulse cooldown (7.5 * 0.78 = 5.85s)",
		scaled_cast and is_equal_approx(boons.pulse_cooldown_duration, 7.5 * 0.78),
		"dur=%.3f" % boons.pulse_cooldown_duration)
	player.stats.remove_modifier(&"test_base_pulse_cd")
	boons.pulse_cooldown_remaining = 0.0

	# 5. Slot.PULSE stays empty -> BoonOffers still rolls 4-realm PULSE core cards normally.
	var offer_rng := RandomNumberGenerator.new()
	offer_rng.seed = 4242
	var offered_pulse_ids := {}
	for _attempt in 40:
		var offers := BoonOffers.pick(boons, offer_rng, 3)
		for card in offers:
			if card.core and card.slot == BoonData.Slot.PULSE:
				offered_pulse_ids[card.id] = true
	_check("Empty PULSE core slot still rolls 4-realm PULSE core boons in BoonOffers",
		not boons.has_pulse_boon() and offered_pulse_ids.size() >= 2,
		"rolled=%s" % str(offered_pulse_ids.keys()))

	# 6. Equipping 4-realm PULSE core boon upgrades C in-place without double-triggering Base Mind Pulse.
	# Wait for prior BaseMindPulseVfx nodes to clear before asserting zero new base VFX.
	for child in get_children():
		if child is BaseMindPulseVfx:
			child.queue_free()
	await _step(2)
	cast_events.clear()
	boons.equip(SORROW_PULSE)
	_check("Equipping Sorrow PULSE occupies Slot.PULSE and flips has_pulse_boon() true",
		boons.has_pulse_boon() and boons.pulse_card() == SORROW_PULSE)
	var sorrow_ok := player.combat_traits.try_activate_c_slot()
	_check("Pressing C after equipping Sorrow PULSE casts ONLY Sorrow PULSE (no Base Mind Pulse double-trigger)",
		sorrow_ok
		and cast_events.size() == 1
		and cast_events[0].card == SORROW_PULSE
		and not bool(cast_events[0].ctx.get("base_pulse", false))
		and _count_base_vfx(self) == 0,
		"events=%d base_vfx=%d" % [cast_events.size(), _count_base_vfx(self)])

	cast_events.clear()
	boons.equip(WRATH_PULSE)
	var wrath_ok := player.combat_traits.try_activate_c_slot()
	_check("Swapping to Wrath PULSE casts ONLY Wrath PULSE (no Base Mind Pulse double-trigger)",
		wrath_ok
		and cast_events.size() == 1
		and cast_events[0].card == WRATH_PULSE
		and not bool(cast_events[0].ctx.get("base_pulse", false))
		and _count_base_vfx(self) == 0)

	# 7. Removing PULSE core boon reverts cleanly to Base Mind Pulse; stagnant_pulse curse locks it.
	boons.remove(WRATH_PULSE.id)
	boons.rift.active_rift_curses.append({"curse_id": "stagnant_pulse", "rooms_left": 1})
	tray.advance_all(0.0)
	_check("stagnant_pulse curse blocks Base Mind Pulse and hides HUD cell as HIDDEN_LOCKED",
		not boons.can_cast_pulse()
		and not player.combat_traits.try_activate_c_slot()
		and pulse_slot.display_state == AbilitySlot.DisplayState.HIDDEN_LOCKED)
	boons.rift.active_rift_curses.clear()
	tray.advance_all(0.0)
	cast_events.clear()
	var revert_ok := player.combat_traits.try_activate_c_slot()
	_check("Clearing stagnant_pulse restores Base Mind Pulse cast",
		revert_ok and cast_events.size() == 1 and bool(cast_events[0].ctx.get("base_pulse", false)))

	close_enemy.queue_free()
	edge_enemy.queue_free()
	far_enemy.queue_free()
	sloth_enemy.queue_free()
	print("BASE MIND PULSE TEST: %d/%d checks passed, %d failed" % [_checks - _failures, _checks, _failures])
	if _failures == 0:
		print("ALL PASSED")
	get_tree().quit(0 if _failures == 0 else 1)
