extends Node
## Real 1280x720 rendered visual proof generator for M5-3 Extreme Measures.
## Captures:
## 1) docs/proof/m5-3/01_realm_boss_extreme_p2.png
## 2) docs/proof/m5-3/02_pride_p3_shattered_crown.png
## 3) docs/proof/m5-3/03_pride_reconciled_ending.png

const SLOTH_BOSS := preload("res://maps/realms/sloth_boss.tscn")
const THRESHOLD := preload("res://levels/climax/threshold_corridor.tscn")

var _out_dir := ""


func _ready() -> void:
	MetaProgression.introduced_realms.assign([0, 1, 2, 3])
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("res://docs/proof/m5-3")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await _frames(3)
	print("M5-3 PROOF START -> %s (viewport=%s)" % [_out_dir, str(get_viewport().get_visible_rect().size)])

	var prev_meta := MetaProgression._payload()
	MetaProgression.reset_profile()
	for r in 4:
		MetaProgression.record_archive(r, true, false)
	MetaProgression.record_archive(-1, false, true)
	MetaProgression.set_edict_rank("h3", 1, false)  # +1 (9 min SimClock)
	MetaProgression.set_edict_rank("h4", 1, false)  # +2 (+15% haste)
	MetaProgression.set_edict_rank("h7", 4, false)  # +10 (Extreme Measures 4)
	var snap := MetaProgression.active_edict_snapshot()

	await _capture_shot_1_realm_boss_extreme_p2(snap)
	await _capture_shot_2_and_3_pride_p3_and_reconciled(snap)

	MetaProgression._restore(prev_meta)
	await _frames(3)
	print("M5-3 PROOF COMPLETE")
	get_tree().quit(0)


func _capture_shot_1_realm_boss_extreme_p2(snap: Dictionary) -> void:
	var stage := SLOTH_BOSS.instantiate() as RealmStage
	stage.campaign = true
	stage.boss_room = true
	stage.room_index = RunDirector.ROOM_BOSS
	stage.run_seed = 5311
	stage.edict_snapshot = snap
	stage.extreme_measures_rank = 4
	stage.floor_timer_remaining = 482.0
	add_child(stage)
	await _frames(10)

	var boss := stage.boss as SlothColossus
	# Push boss cleanly across the 75% Extreme Measures early P2 threshold
	boss.health.apply_damage(boss.health.max_health * 0.30, Hitbox.BodyPart.BODY, stage.player, {"true_damage": true})
	await _frames(4)

	# Frame a crisp 3/4 combat view showcasing the Colossus, its golden-obsidian ExtremeCrownAura,
	# the triple-wave slam shockwave, and mid-flight amber splinter projectiles.
	var cam := Camera3D.new()
	cam.fov = 56.0
	stage.add_child(cam)
	var boss_pos := boss.global_position
	cam.global_position = boss_pos + Vector3(6.8, 4.4, 10.6)
	cam.look_at(boss_pos + Vector3(0.0, 3.0, 0.0), Vector3.UP)
	cam.current = true

	# Trigger Kind 0 (Triple-Wave Chrono Shockwave) + Kind 2 amber splinters for high-readability action
	if is_instance_valid(boss.active_attack):
		boss.active_attack.cancel()
		boss.active_attack = null
	boss.start_attack(0)
	if is_instance_valid(boss.active_attack):
		boss.active_attack._release()
		boss.active_attack._fire_extreme_ray_splinters()
	if is_instance_valid(stage.edict_overlay):
		stage.edict_overlay.update_state(int(snap["total_heat"]), stage.floor_timer, stage.get_extreme_measures_rank())
	await _frames(10)
	await _capture("01_realm_boss_extreme_p2.png")

	cam.queue_free()
	stage.queue_free()
	await _frames(4)


func _capture_shot_2_and_3_pride_p3_and_reconciled(snap: Dictionary) -> void:
	var corridor := THRESHOLD.instantiate()
	corridor.set("edict_snapshot", snap)
	corridor.set("extreme_measures_rank", 4)
	corridor.set("floor_timer_remaining", 412.0)
	add_child(corridor)
	await _frames(8)

	corridor.call("_start_duel")
	await _frames(4)
	var duel := corridor.get("encounter") as DoppelgangerSpawn
	var boss := duel.boss as FlawlessDoppelganger
	var player := corridor.get("player") as Player

	# Fast-forward spawn sequence into live COMBAT
	duel.crown.reparent(boss.visual.crown_anchor, true)
	duel.crown.position = Vector3.ZERO
	duel.crown.scale = boss.visual.crown_fit
	if is_instance_valid(duel.carrier):
		duel.carrier.queue_free()
		duel.carrier = null
	boss.visual.show()
	boss.visual.set_print_progress(1.0)
	boss.set_combat_active(true)
	duel.phase = DoppelgangerSpawn.Phase.COMBAT
	duel._unlock_player()
	duel.hud.set_combat_visible(true)

	# Position player cleanly facing Pride in the corridor arena
	player.set_physics_process(false)
	player.global_position = boss.global_position + Vector3(0.0, 0.05, 8.2)
	player.rotation.y = 0.0
	await _frames(4)

	# Trigger Phase 3 Shattered Crown via lethal blow 1 + complete awakening
	boss.health.apply_damage(boss.health.max_health * 2.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	boss._tick_p3_awakening(FlawlessDoppelganger.P3_AWAKENING_DURATION + 0.1)
	boss._update_crown_shards(0.35)

	# Trigger Fear Prism Beam + Platinum Verdict Bolt & Wrath Crescent Echo so P3 spectacle reads cleanly
	boss._echo_cursor = FlawlessDoppelganger.EchoKind.FEAR_PRISM_BEAM
	boss.trigger_next_echo()
	boss._echo_cursor = FlawlessDoppelganger.EchoKind.WRATH_FISSURE
	boss.trigger_next_echo()
	boss._beam_visual_left = 2.0

	# Show the P3 editorial title banner cleanly
	duel.label.text = "三阶段 · 破碎王冠"
	duel.label.show()
	duel._banner_left = 4.0

	# Set up a crisp 3/4 hero camera framing fractured obsidian-gold Pride,
	# the 3 orbiting CrownPrismShards with crystal tethers, and active echo beam/crescents.
	var cam := Camera3D.new()
	cam.fov = 52.0
	corridor.add_child(cam)
	var bpos := boss.global_position
	cam.global_position = bpos + Vector3(3.6, 2.35, 6.2)
	cam.look_at(bpos + Vector3(0.0, 1.65, 0.0), Vector3.UP)
	cam.current = true

	await _frames(5)
	await _capture("02_pride_p3_shattered_crown.png")

	# --- Shot 3: P3 Defeated -> ReconciliationSequence + M5-1 First-Clear Heat Bounty Banner ---
	cam.current = false
	cam.queue_free()
	boss.health.apply_damage(boss.health.max_health * 2.0, Hitbox.BodyPart.BODY, player, {"true_damage": true})
	duel.phase_elapsed = 2.35
	duel._physics_process(0.05)
	await _frames(8)

	# Place the fallen crown calmly on the obsidian floor in front of the player & frame it warmly
	var ending := corridor.get("ending_sequence") as ReconciliationSequence
	if is_instance_valid(ending) and is_instance_valid(ending.fallen_crown):
		ending.fallen_crown.freeze = true
		ending.fallen_crown.global_position = Vector3(0.0, 0.08, -50.0)
		ending.fallen_crown.rotation = Vector3(0.08, 0.42, -0.05)
		if is_instance_valid(ending.crown) and ending.crown.has_method("set_emission_strength"):
			ending.crown.call("set_emission_strength", 0.95)
	var rec_cam := Camera3D.new()
	rec_cam.fov = 44.0
	corridor.add_child(rec_cam)
	rec_cam.global_position = Vector3(0.52, 0.72, -48.55)
	rec_cam.look_at(Vector3(0.0, 0.14, -50.1), Vector3.UP)
	rec_cam.current = true

	var key := OmniLight3D.new()
	key.light_color = Color(1.0, 0.90, 0.72)
	key.light_energy = 0.45
	key.omni_range = 6.0
	corridor.add_child(key)
	key.global_position = Vector3(0.45, 1.4, -49.3)

	# Display the M5-1 Pride First-Clear Bounty Claimed banner alongside the reconciliation prompt
	corridor.call("notify_bounty_claimed", {
		"claimed": true,
		"weapon_id": "obsidian_pistol",
		"tier": 1,
		"boss_slot": "pride",
		"anchors_granted": 1,
	})
	await _frames(5)
	await _capture("03_pride_reconciled_ending.png")

	rec_cam.queue_free()
	corridor.queue_free()
	await _frames(4)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full := _out_dir.path_join(filename)
	var err := img.save_png(full)
	print("CAPTURED %s (%dx%d err=%d)" % [full, img.get_width(), img.get_height(), err])
