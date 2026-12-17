extends Node3D
## Headless end-to-end integration test for M4 five-weapon arsenal:
## MetaProgressionStore unlock -> Lv.1..5 upgrade -> equip -> Player.equip_weapon()
## -> fire / secondary / reload / beam / spin-up / move-speed scaling / audio playback.

const PLAYER_SCENE := preload("res://actors/player/player.tscn")

var _checks := 0
var _failures := 0
var _profile_path := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.create_timer(90, true).timeout.connect(func(): tree.quit(2))
	seed(20261205)

	_profile_path = "user://meta_weapons_arsenal_test_%d.json" % OS.get_process_id()
	var store := await _test_catalog_resources_and_meta_progression()
	_test_procedural_audio_differentiation()
	await _test_full_player_arsenal_combat(store)

	if is_instance_valid(store):
		store.queue_free()
	tree.paused = false
	for child in get_children():
		child.queue_free()
	await _frames(3)
	_cleanup_profile(_profile_path)
	OS.delay_msec(100)
	print("WEAPONS ARSENAL: %d checks, %d failures" % [_checks, _failures])
	tree.quit(1 if _failures > 0 else 0)


func _test_catalog_resources_and_meta_progression() -> MetaProgressionStore:
	var expected_views := {
		"obsidian_pistol": "ObsidianPistolView",
		"rifle": "RifleView",
		"shotgun": "ShotgunView",
		"gatling": "GatlingView",
		"laser": "LaserView",
	}
	var expected_sounds := {
		"obsidian_pistol": "gun_pistol",
		"rifle": "gun_rifle",
		"shotgun": "gun_shotgun",
		"gatling": "gun_gatling",
		"laser": "gun_laser",
	}

	var loaded_data: Dictionary = {}
	var resources_ok := true
	for id: String in WeaponCatalog.IDS:
		var spec := WeaponCatalog.get_spec(id)
		var view_path := WeaponCatalog.view_scene_path(id)
		if spec == null or not ResourceLoader.exists(spec.data_path) or not ResourceLoader.exists(view_path):
			resources_ok = false
			continue
		var res := load(spec.data_path) as WeaponData
		if res == null or res.weapon_id != id or res.display_name != spec.display_name \
				or res.view_scene == null or res.view_scene.resource_path != view_path \
				or res.gunshot_sound != expected_sounds[id]:
			resources_ok = false
			continue
		var inst := res.view_scene.instantiate() as Node3D
		if inst == null or inst.name != expected_views[id]:
			resources_ok = false
		if inst != null:
			inst.free()
		loaded_data[id] = res
	_check("all 5 WeaponCatalog entries resolve matching .tres, *_view.tscn, and gunshot_sound", resources_ok)

	var pistol_res := loaded_data.get("obsidian_pistol") as WeaponData
	var highest_single_ok := pistol_res != null and is_equal_approx(pistol_res.damage, 40.0)
	for id: String in ["rifle", "shotgun", "gatling", "laser"]:
		var res := loaded_data.get(id) as WeaponData
		if res == null or res.damage >= 40.0:
			highest_single_ok = false
	_check("obsidian_pistol (40.0) remains strictly highest single-shot WeaponData.damage", highest_single_ok)

	var rifle_res := loaded_data.get("rifle") as WeaponData
	var shotgun_res := loaded_data.get("shotgun") as WeaponData
	var gatling_res := loaded_data.get("gatling") as WeaponData
	var laser_res := loaded_data.get("laser") as WeaponData
	_check("four new .tres configs declare distinct archetypes (auto ADS, multi-pellet, spin-up, beam)",
		rifle_res.fire_mode == WeaponData.FireMode.AUTO
		and rifle_res.secondary_mode == WeaponData.SecondaryMode.ADS
		and shotgun_res.pellets >= 6 and shotgun_res.hip_spread > rifle_res.hip_spread
		and shotgun_res.shake_degrees > rifle_res.shake_degrees
		and gatling_res.spin_up_time > 0.0 and gatling_res.spin_move_scale < 1.0
		and gatling_res.magazine_size >= 60
		and laser_res.is_beam and laser_res.beam_dps > 0.0
		and laser_res.beam_heat_rate > 0.0 and laser_res.beam_max_damage_scale > 1.5
		and is_equal_approx(laser_res.hip_spread, 0.0) and is_equal_approx(laser_res.ads_spread, 0.0))

	var store := MetaProgressionStore.new()
	store.override_path = _profile_path
	add_child(store)
	await _frames(1)

	_check("fresh MetaProgressionStore starts with only obsidian_pistol Lv.1 unlocked and equipped",
		store.is_weapon_unlocked("obsidian_pistol")
		and store.get_weapon_level("obsidian_pistol") == 1
		and store.equipped_weapon == "obsidian_pistol"
		and not store.is_weapon_unlocked("rifle")
		and not store.is_weapon_unlocked("shotgun")
		and not store.is_weapon_unlocked("gatling")
		and not store.is_weapon_unlocked("laser"))

	var total_unlock_cost := 0
	var total_anchor_cost := 0
	for id: String in WeaponCatalog.IDS:
		total_unlock_cost += WeaponCatalog.unlock_cost(id)
		for lvl in range(WeaponCatalog.MIN_LEVEL, WeaponCatalog.MAX_LEVEL):
			total_anchor_cost += WeaponCatalog.upgrade_anchor_cost(id, lvl)
	_check("catalog unlock costs sum to 470 will_shards and Lv.1..5 anchors sum to 50",
		total_unlock_cost == 470 and total_anchor_cost == 50)

	_check("insufficient will_shards blocks unlocking laser cleanly",
		not store.unlock_weapon("laser") and not store.is_weapon_unlocked("laser"))

	_check("funding exact 470 will_shards and 50 reality_anchors succeeds",
		store.settle_run("arsenal-fund-all", total_unlock_cost, total_anchor_cost))

	var unlock_ok := true
	for id: String in ["rifle", "shotgun", "gatling", "laser"]:
		if not store.unlock_weapon(id) or not store.is_weapon_unlocked(id) or store.get_weapon_level(id) != 1:
			unlock_ok = false
	_check("all 4 non-default weapons unlock via MetaProgressionStore and exhaust exact 470 will_shards",
		unlock_ok and store.will_shards == 0)

	var upgrade_ok := true
	for id: String in WeaponCatalog.IDS:
		for target_lvl in range(2, WeaponCatalog.MAX_LEVEL + 1):
			if not store.upgrade_weapon(id) or store.get_weapon_level(id) != target_lvl:
				upgrade_ok = false
		if store.upgrade_weapon(id):
			upgrade_ok = false
	_check("all 5 weapons upgrade Lv.1->Lv.5 via MetaProgressionStore and exhaust exact 50 reality_anchors",
		upgrade_ok and store.reality_anchors == 0)

	var equip_ok := true
	for id: String in WeaponCatalog.IDS:
		if not store.equip_weapon(id) or store.equipped_weapon != id:
			equip_ok = false
	_check("MetaProgressionStore equips each of the 5 unlocked weapons cleanly", equip_ok)

	var cold := MetaProgressionStore.new()
	cold.override_path = _profile_path
	add_child(cold)
	var persist_ok := cold.equipped_weapon == "laser" and cold.will_shards == 0 and cold.reality_anchors == 0
	for id: String in WeaponCatalog.IDS:
		if not cold.is_weapon_unlocked(id) or cold.get_weapon_level(id) != WeaponCatalog.MAX_LEVEL:
			persist_ok = false
	_check("cold reload persists all 5 unlocked Lv.5 weapons and equipped selection", persist_ok)
	cold.queue_free()

	return store


func _test_procedural_audio_differentiation() -> void:
	ProceduralAudio._cache.clear()
	seed(20261205)
	var expected_rand := randi()
	seed(20261205)
	ProceduralAudio.prepare_arsenal()
	_check("prepare_arsenal() leaves global RNG completely untouched", randi() == expected_rand)

	var kinds := ["gun_pistol", "gun_pistol_fan", "gun_rifle", "gun_shotgun", "gun_gatling", "gun_laser"]
	var fingerprints: Dictionary = {}
	var streams: Dictionary = {}
	var all_valid := true
	var all_unique := true
	var all_deterministic := true
	var first_ms := int(0.001 * ProceduralAudio.SAMPLE_RATE)

	for kind: String in kinds:
		var wav := ProceduralAudio.generate(kind)
		streams[kind] = wav
		if wav == null or wav.mix_rate != ProceduralAudio.SAMPLE_RATE or not wav.stereo \
				or wav.format != AudioStreamWAV.FORMAT_16_BITS or wav.data.size() < 4000:
			all_valid = false
			continue
		var peak := _peak(wav)
		var peak_db := _db(peak)
		var flat := _flat_sample_count(wav)
		if peak <= 2000 or peak_db < -5.5 or peak_db > -1.0 \
				or flat * 100 >= wav.data.size():
			all_valid = false
		var fp := _fingerprint(wav.data)
		if fingerprints.has(fp):
			all_unique = false
		fingerprints[fp] = kind
		if ProceduralAudio._generate_uncached(kind).data != wav.data:
			all_deterministic = false

	_check("all 6 arsenal gun streams are 44.1 kHz stereo PCM16, calibrated level, non-clipping", all_valid)
	_check("all 6 arsenal gun streams have unique waveforms", all_unique)
	_check("all 6 arsenal gun streams regenerate byte-identically", all_deterministic)

	var pistol_wav := streams["gun_pistol"] as AudioStreamWAV
	var fan_wav := streams["gun_pistol_fan"] as AudioStreamWAV
	var rifle_wav := streams["gun_rifle"] as AudioStreamWAV
	var shotgun_wav := streams["gun_shotgun"] as AudioStreamWAV
	var gatling_wav := streams["gun_gatling"] as AudioStreamWAV
	var laser_wav := streams["gun_laser"] as AudioStreamWAV
	var shotgun_sub := _tone_energy(shotgun_wav, 48.0)
	var gatling_sub := _tone_energy(gatling_wav, 48.0)
	var laser_hum := _tone_energy(laser_wav, 62.5)
	var rifle_hum := _tone_energy(rifle_wav, 62.5)

	_check("shotgun has longest boom (>0.45s) and stronger sub-bass than gatling",
		shotgun_wav.get_length() > 0.45 and shotgun_sub > gatling_sub)
	_check("gatling is tightest ballistic shot and pistol heavy shot is longer than pistol fan cadence",
		gatling_wav.get_length() < rifle_wav.get_length() and pistol_wav.get_length() > fan_wav.get_length())
	_check("laser loop carries distinct 62.5 Hz reactor harmonic energy over ballistic rifle",
		laser_hum > 0.04 and laser_hum > rifle_hum * 2.5)


func _test_full_player_arsenal_combat(store: MetaProgressionStore) -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	player.combat_enabled = true
	add_child(player)
	player.set_physics_process(false)
	player.weapon.set_process(false)

	var target := _make_target(Vector3(0.0, 1.6, -5.0), Vector3(6.0, 6.0, 1.0), 10000.0)
	var health := target.health as Health
	var hitbox := target.hitbox as Hitbox
	await _physics_frames(3)
	player.aim_at(target.root.global_position)

	var w := player.weapon

	# 1. Obsidian Revolver: 80.0 base damage, no ADS, right-click Fan Hammer, auto-reload, Lv.5 scaling
	store.equip_weapon("obsidian_pistol")
	_check("Player.equip_weapon loads obsidian_pistol Lv.1 with gun_pistol audio",
		player.equip_weapon(store.equipped_weapon, 1)
		and w.data.weapon_id == "obsidian_pistol"
		and w._view.name == "ObsidianPistolView"
		and w._gunshot == ProceduralAudio.generate("gun_pistol")
		and not w.can_ads()
		and is_equal_approx(w.get_move_speed_scale(), 1.0))

	player.stats.set_modifier(&"test_no_crit", {Stats.CRIT_CHANCE: {"add": -1.0}})
	w.data.hip_spread = 0.0
	var hp := health.health
	var pistol_fired := w.try_fire()
	_check("revolver single shot deals exact 40.0 damage and plays audio voice",
		pistol_fired
		and is_equal_approx(hp - health.health, 40.0)
		and _has_playing_voice(w, ProceduralAudio.generate("gun_pistol")))

	w._process(0.25)
	var fan_counts := {"started": 0, "finished": 0, "reloaded": 0}
	var on_fan_start := func(): fan_counts.started += 1
	var on_fan_end := func(): fan_counts.finished += 1
	var on_reloaded := func(): fan_counts.reloaded += 1
	w.fan_hammer_started.connect(on_fan_start)
	w.fan_hammer_finished.connect(on_fan_end)
	w.reload_finished.connect(on_reloaded)
	for voice in w._shot_voices:
		voice.stop()
	var hp_fan := health.health
	var fan_ok := w.try_fan_hammer()
	var fan_audio_ok := _has_playing_voice(w, ProceduralAudio.generate("gun_pistol_fan")) \
		and not _has_playing_voice(w, ProceduralAudio.generate("gun_pistol"))
	for _i in 12:
		w._process(0.05)
	_check("revolver fan hammer dumps remaining 5 rounds, deals damage, plays gun_pistol_fan, and triggers reload",
		fan_ok and fan_audio_ok and fan_counts.started == 1 and fan_counts.finished == 1
		and hp_fan - health.health > 100.0
		and w.is_reloading())
	for _i in 20:
		w._process(0.05)
	_check("revolver completes auto-reload back to full 6-round cylinder",
		fan_counts.reloaded == 1 and not w.is_reloading() and w.ammo == 6)
	w.fan_hammer_started.disconnect(on_fan_start)
	w.fan_hammer_finished.disconnect(on_fan_end)
	w.reload_finished.disconnect(on_reloaded)

	player.equip_weapon("obsidian_pistol", store.get_weapon_level("obsidian_pistol"))
	var pistol_lv5 := WeaponCatalog.level_spec("obsidian_pistol", 5)
	_check("revolver Lv.5 scales damage (68.0) and magazine (8)",
		is_equal_approx(w.data.damage, 40.0 * pistol_lv5.damage_mul)
		and w.magazine_capacity() == 8 and w.ammo == 8)

	# 2. Rifle: AUTO fire, ADS zoom + move penalty + tighter spread, tactical reload, Lv.5 scaling
	store.equip_weapon("rifle")
	var rifle_base := load("res://weapons/rifle/rifle.tres") as WeaponData
	_check("Player.equip_weapon loads rifle Lv.1 with RifleView and gun_rifle audio",
		player.equip_weapon(store.equipped_weapon, 1)
		and w.data.weapon_id == "rifle"
		and w._view.name == "RifleView"
		and w._gunshot == ProceduralAudio.generate("gun_rifle")
		and w.can_ads())

	var hip_spread_rifle := w.spread_degrees()
	w.aiming = true
	_check("rifle ADS zooms FOV, slows movement, and tightens spread",
		w.aiming
		and is_equal_approx(w.fov_for(75.0), rifle_base.ads_fov)
		and is_equal_approx(w.get_move_speed_scale(), rifle_base.ads_move_scale)
		and w.spread_degrees() < hip_spread_rifle)
	w.aiming = false

	w.data.hip_spread = 0.0
	w.data.spread_per_shot = 0.0
	var hp_rifle := health.health
	var ammo_rifle_start := w.ammo
	w.set_trigger_held(true)
	for _i in 4:
		w._process(rifle_base.fire_interval)
	w.set_trigger_held(false)
	var rifle_shots := ammo_rifle_start - w.ammo
	_check("rifle full-auto fires multiple rounds, deals exact base damage, and plays gun_rifle",
		rifle_shots >= 3
		and is_equal_approx(hp_rifle - health.health, float(rifle_shots) * rifle_base.damage)
		and _has_playing_voice(w, ProceduralAudio.generate("gun_rifle")))

	w.try_reload()
	_check("rifle tactical reload starts cleanly", w.is_reloading())
	for _i in 35:
		w._process(0.05)
	_check("rifle tactical reload restores full 30-round magazine",
		not w.is_reloading() and w.ammo == rifle_base.magazine_size)

	player.equip_weapon("rifle", store.get_weapon_level("rifle"))
	var rifle_lv5 := WeaponCatalog.level_spec("rifle", 5)
	_check("rifle Lv.5 scales damage, fire_interval, and magazine",
		is_equal_approx(w.data.damage, rifle_base.damage * rifle_lv5.damage_mul)
		and is_equal_approx(w.data.fire_interval, rifle_base.fire_interval / rifle_lv5.fire_rate_mul)
		and w.magazine_capacity() == ceili(float(rifle_base.magazine_size) * rifle_lv5.magazine_mul))

	# 3. Shotgun: multi-pellet close burst, strong recoil/shake, ADS choke, Lv.5 pellet_spread_mul
	store.equip_weapon("shotgun")
	var shotgun_base := load("res://weapons/shotgun/shotgun.tres") as WeaponData
	_check("Player.equip_weapon loads shotgun Lv.1 with ShotgunView and gun_shotgun audio",
		player.equip_weapon(store.equipped_weapon, 1)
		and w.data.weapon_id == "shotgun"
		and w._view.name == "ShotgunView"
		and w._gunshot == ProceduralAudio.generate("gun_shotgun")
		and w.data.pellets == shotgun_base.pellets)

	var shotgun_kick := {"pitch": 0.0, "shake": 0.0}
	var on_recoil := func(pitch: float, _yaw: float, _manual: float): shotgun_kick.pitch = pitch
	var on_shake := func(deg: float, _fov: float, _dur: float): shotgun_kick.shake = deg
	w.recoil.connect(on_recoil)
	w.shake.connect(on_shake)
	var hp_shotgun := health.health
	var shotgun_fired := w.try_fire()
	var shotgun_dealt := hp_shotgun - health.health
	w.recoil.disconnect(on_recoil)
	w.shake.disconnect(on_shake)
	_check("shotgun fires multi-pellet close burst (> single pellet) with heavy kick/shake and gun_shotgun audio",
		shotgun_fired
		and shotgun_dealt >= shotgun_base.damage * 4.0
		and shotgun_dealt <= shotgun_base.damage * float(shotgun_base.pellets) + 0.01
		and is_equal_approx(shotgun_kick.pitch, shotgun_base.camera_kick)
		and is_equal_approx(shotgun_kick.shake, shotgun_base.shake_degrees)
		and _has_playing_voice(w, ProceduralAudio.generate("gun_shotgun")))

	var shotgun_hip_spread := w.spread_degrees()
	w.aiming = true
	_check("shotgun ADS choke tightens spread and slows movement",
		w.can_ads() and w.aiming
		and is_equal_approx(w.fov_for(75.0), shotgun_base.ads_fov)
		and w.spread_degrees() < shotgun_hip_spread)
	w.aiming = false

	w.try_reload()
	for _i in 45:
		w._process(0.05)
	_check("shotgun reload restores full 7-round drum",
		not w.is_reloading() and w.ammo == shotgun_base.magazine_size)

	var shotgun_lv1_spread := w.data.hip_spread
	player.equip_weapon("shotgun", store.get_weapon_level("shotgun"))
	var shotgun_lv5 := WeaponCatalog.level_spec("shotgun", 5)
	_check("shotgun Lv.5 tightens pellet spread via pellet_spread_mul and scales damage/magazine",
		is_equal_approx(w.data.hip_spread, shotgun_lv1_spread * shotgun_lv5.special_stat_value)
		and w.data.hip_spread < shotgun_lv1_spread
		and is_equal_approx(w.data.damage, shotgun_base.damage * shotgun_lv5.damage_mul)
		and w.magazine_capacity() == ceili(float(shotgun_base.magazine_size) * shotgun_lv5.magazine_mul))

	# 4. Gatling: spin-up gating, move-speed penalty & recovery, sustained rapid fire, Lv.5 faster spin-up
	store.equip_weapon("gatling")
	var gatling_base := load("res://weapons/gatling/gatling.tres") as WeaponData
	_check("Player.equip_weapon loads gatling Lv.1 with GatlingView and gun_gatling audio",
		player.equip_weapon(store.equipped_weapon, 1)
		and w.data.weapon_id == "gatling"
		and w._view.name == "GatlingView"
		and w._gunshot == ProceduralAudio.generate("gun_gatling")
		and not w.can_ads()
		and w.ammo == gatling_base.magazine_size)

	_check("gatling rejects immediate try_fire() before spin-up",
		not w.try_fire() and w.ammo == gatling_base.magazine_size and is_equal_approx(w.get_move_speed_scale(), 1.0))

	w.data.hip_spread = 0.0
	w.data.spread_per_shot = 0.0
	w.set_trigger_held(true)
	w._process(0.25)
	var mid_spin_scale := w.get_move_speed_scale()
	_check("gatling mid spin-up slows movement without firing",
		w.is_spinning() and not w.is_spun_up()
		and mid_spin_scale < 1.0 and mid_spin_scale > gatling_base.spin_move_scale
		and w.ammo == gatling_base.magazine_size)

	var hp_gatling := health.health
	w._process(0.35)
	for _i in 4:
		w._process(gatling_base.fire_interval)
	var gatling_shots := gatling_base.magazine_size - w.ammo
	_check("gatling reaches full spin-up with move penalty, fires rapidly, and plays gun_gatling",
		w.is_spun_up()
		and is_equal_approx(w.get_move_speed_scale(), gatling_base.spin_move_scale)
		and gatling_shots >= 4
		and is_equal_approx(hp_gatling - health.health, float(gatling_shots) * gatling_base.damage)
		and _has_playing_voice(w, ProceduralAudio.generate("gun_gatling")))

	w.set_trigger_held(false)
	w._process(0.6)
	_check("gatling spins down and restores move speed scale to 1.0",
		not w.is_spinning() and is_equal_approx(w.get_move_speed_scale(), 1.0))

	w.try_reload()
	for _i in 50:
		w._process(0.05)
	_check("gatling tactical reload restores full 90-round drum",
		not w.is_reloading() and w.ammo == gatling_base.magazine_size)

	# Continuous fire drives gatling into overheat lockout and vents cleanly
	w.ammo = 100
	w.set_trigger_held(true)
	w._process(0.5)
	for _i in 95:
		if w.is_overheated():
			break
		w._process(gatling_base.fire_interval)
	var hit_overheat := w.is_overheated()
	var blocked_while_overheated := not w.try_fire()
	w.set_trigger_held(false)
	for _i in 40:
		w._process(0.05)
	_check("gatling continuous fire triggers overheat lockout and recovers after cooldown",
		hit_overheat and blocked_while_overheated and not w.is_overheated()
		and is_equal_approx(w.overheat_heat, 0.0))

	player.equip_weapon("gatling", store.get_weapon_level("gatling"))
	var gatling_lv5 := WeaponCatalog.level_spec("gatling", 5)
	var expected_lv5_mag := ceili(float(gatling_base.magazine_size) * gatling_lv5.magazine_mul)
	w.set_trigger_held(true)
	w._process(0.42) # < Lv.1 spin_up_time (0.55), > Lv.5 spin_up_time (0.55 * 0.72 = 0.396)
	_check("gatling Lv.5 spins up faster than Lv.1 and fires with scaled magazine",
		w.is_spun_up()
		and w.magazine_capacity() == expected_lv5_mag
		and w.ammo == expected_lv5_mag - 1)
	w.set_trigger_held(false)
	w._process(0.6)

	# 5. Laser: continuous zero-spread beam, heat ramp damage scaling, cooling, reload, Lv.5 scaling
	store.equip_weapon("laser")
	var laser_base := load("res://weapons/laser/laser.tres") as WeaponData
	_check("Player.equip_weapon loads laser Lv.1 with LaserView, zero spread, and gun_laser audio",
		player.equip_weapon(store.equipped_weapon, 1)
		and w.data.weapon_id == "laser"
		and w._view.name == "LaserView"
		and w._gunshot == ProceduralAudio.generate("gun_laser")
		and w.data.is_beam
		and is_equal_approx(w.spread_degrees(), 0.0)
		and not w.try_fire())

	var hp_beam_low := health.health
	w.set_trigger_held(true)
	for _i in 4:
		w._process(0.1)
	var low_heat_dmg := hp_beam_low - health.health
	var beam_vis := w.get_beam_visual()
	_check("laser hold activates beam visual, hits Hitbox, drains energy, and plays gun_laser",
		w.is_beam_active()
		and w.is_beam_hitting()
		and w.get_beam_hit_collider() == hitbox
		and beam_vis != null and beam_vis.visible
		and w.ammo < laser_base.magazine_size
		and w.get_beam_heat() > 0.1
		and _has_playing_voice(w, ProceduralAudio.generate("gun_laser")))

	# Ramp beam heat to max (1.0) in 1.2s more (0.4 + 1.2 = 1.6s)
	for _i in 12:
		w._process(0.1)
	var hp_beam_high := health.health
	for _i in 4:
		w._process(0.1)
	var high_heat_dmg := hp_beam_high - health.health
	_check("laser heated beam deals strictly higher DPS (approaching beam_max_damage_scale)",
		is_equal_approx(w.get_beam_heat(), 1.0)
		and is_equal_approx(w.get_beam_damage_scale(), laser_base.beam_max_damage_scale)
		and high_heat_dmg > low_heat_dmg * 1.40)

	w.set_trigger_held(false)
	w._process(0.5)
	_check("releasing laser stops beam, hides visual, and cools beam_heat",
		not w.is_beam_active()
		and not beam_vis.visible
		and w.get_beam_heat() < 1.0)

	w.try_reload()
	for _i in 35:
		w._process(0.05)
	_check("laser reload restores full energy battery",
		not w.is_reloading() and w.ammo == laser_base.magazine_size)

	player.equip_weapon("laser", store.get_weapon_level("laser"))
	var laser_lv5 := WeaponCatalog.level_spec("laser", 5)
	_check("laser Lv.5 scales beam_dps and magazine without mutating global Player Stats",
		is_equal_approx(w.data.beam_dps, laser_base.beam_dps * laser_lv5.damage_mul)
		and w.magazine_capacity() == ceili(float(laser_base.magazine_size) * laser_lv5.magazine_mul)
		and is_equal_approx(player.stats.get_value(Stats.DAMAGE), 1.0)
		and is_equal_approx(player.stats.get_value(Stats.FIRE_RATE), 1.0)
		and is_equal_approx(player.stats.get_value(Stats.MAGAZINE_SIZE), 1.0))

	store.equip_weapon("gatling")
	store.apply_to_player(player)
	_check("MetaProgressionStore.apply_to_player syncs equipped weapon and Lv.5 progression onto Player",
		player.equipped_weapon_id == "gatling"
		and player.equipped_weapon_level == WeaponCatalog.MAX_LEVEL
		and w.data.weapon_id == "gatling"
		and w._view.name == "GatlingView")

	w.deactivate()
	target.root.queue_free()
	player.queue_free()
	await _frames(2)

	await _test_player_runtime_wiring(store)


func _test_player_runtime_wiring(store: MetaProgressionStore) -> void:
	# Floor so Player._physics_process() accelerates on ground with deterministic speed.
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(80.0, 1.0, 80.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	add_child(floor_body)

	var player := PLAYER_SCENE.instantiate() as Player
	player.combat_enabled = true
	player.position = Vector3(0.0, 0.1, 0.0)
	add_child(player)
	player.set_physics_process(false)
	player.weapon.set_process(false)

	var head_target := _make_target(Vector3(0.0, 1.6, -5.0), Vector3(6.0, 6.0, 1.0), 10000.0)
	var head_health := head_target.health as Health
	var head_hitbox := head_target.hitbox as Hitbox
	head_hitbox.body_part = Hitbox.BodyPart.HEAD
	await _physics_frames(3)

	var w := player.weapon

	# A. Player._physics_process() applies Weapon.get_move_speed_scale() for gatling spin-up and single-applied ADS.
	var gatling_base := load("res://weapons/gatling/gatling.tres") as WeaponData
	player.equip_weapon("gatling", 1)
	Input.action_press("move_forward")
	for _i in 30:
		player._physics_process(0.05)
	var gatling_idle_speed := Vector2(player.velocity.x, player.velocity.z).length()

	w.set_trigger_held(true)
	w._process(0.6)
	for _i in 30:
		player._physics_process(0.05)
	var gatling_spin_speed := Vector2(player.velocity.x, player.velocity.z).length()
	w.set_trigger_held(false)
	w._process(0.6)

	_check("Player._physics_process applies gatling spin-up move speed penalty via weapon.get_move_speed_scale()",
		is_equal_approx(gatling_idle_speed, player.jog_speed)
		and absf(gatling_spin_speed - player.jog_speed * gatling_base.spin_move_scale) < 0.05)

	var rifle_base := load("res://weapons/rifle/rifle.tres") as WeaponData
	player.equip_weapon("rifle", 1)
	Input.action_press("aim")
	for _i in 30:
		player._physics_process(0.05)
	var rifle_ads_speed := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("aim")
	Input.action_release("move_forward")

	_check("Player._physics_process applies rifle ads_move_scale exactly once without double-scaling",
		absf(rifle_ads_speed - player.jog_speed * rifle_base.ads_move_scale) < 0.05)

	# B. Player.equip_weapon() syncs ads_crit_mul to Weapon runtime for rifle Lv.5 and clears it on downgrade.
	player.position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.aim_at(head_target.root.global_position)
	player.equip_weapon("rifle", store.get_weapon_level("rifle"))
	var rifle_lv5 := WeaponCatalog.level_spec("rifle", 5)
	w.data.hip_spread = 0.0
	w.data.ads_spread = 0.0

	w.aiming = false
	var hp_hip := head_health.health
	var hip_ok := w.try_fire()
	var hip_head_dmg := hp_hip - head_health.health

	w._process(0.25)
	w.aiming = true
	var hp_ads := head_health.health
	var ads_ok := w.try_fire()
	var ads_head_dmg := hp_ads - head_health.health
	w.aiming = false

	var expected_hip := rifle_base.damage * rifle_lv5.damage_mul * head_health.headshot_multiplier
	var expected_ads := expected_hip * rifle_lv5.special_stat_value
	_check("Player.equip_weapon syncs rifle Lv.5 ads_crit_mul (1.20x) only during ADS headshots",
		hip_ok and ads_ok
		and is_equal_approx(hip_head_dmg, expected_hip)
		and is_equal_approx(ads_head_dmg, expected_ads))

	player.equip_weapon("rifle", 1)
	w.data.ads_spread = 0.0
	w._process(0.25)
	w.aiming = true
	var hp_lv1_ads := head_health.health
	var lv1_ads_ok := w.try_fire()
	var lv1_ads_dmg := hp_lv1_ads - head_health.health
	w.aiming = false
	_check("downgrading rifle to Lv.1 resets ads_crit_mul override to 1.0",
		lv1_ads_ok and is_equal_approx(lv1_ads_dmg, rifle_base.damage * head_health.headshot_multiplier))

	# C. Player.equip_weapon() syncs beam_heat_mul to Weapon runtime (ammo drain + cooling) without nerfing DPS ramp.
	head_hitbox.body_part = Hitbox.BodyPart.BODY
	player.equip_weapon("laser", 1)
	w.beam_heat = 0.0
	w._beam_ammo_accum = 0.0
	var hp_l1 := head_health.health
	var ammo_l1_before := w.ammo
	w.set_trigger_held(true)
	for _i in 10:
		w._process(0.1)
	var dmg_l1 := hp_l1 - head_health.health
	var spent_l1 := ammo_l1_before - w.ammo
	var heat_l1_peak := w.get_beam_heat()
	w.set_trigger_held(false)
	w._process(0.2)
	var cool_drop_l1 := heat_l1_peak - w.get_beam_heat()

	player.equip_weapon("laser", store.get_weapon_level("laser"))
	var laser_lv5 := WeaponCatalog.level_spec("laser", 5)
	w.beam_heat = 0.0
	w._beam_ammo_accum = 0.0
	var hp_l5 := head_health.health
	var ammo_l5_before := w.ammo
	w.set_trigger_held(true)
	for _i in 10:
		w._process(0.1)
	var dmg_l5 := hp_l5 - head_health.health
	var spent_l5 := ammo_l5_before - w.ammo
	var heat_l5_peak := w.get_beam_heat()
	w.set_trigger_held(false)
	w._process(0.2)
	var cool_drop_l5 := heat_l5_peak - w.get_beam_heat()

	_check("Player.equip_weapon syncs laser Lv.5 beam_heat_mul (0.75x ammo drain, faster cooling, exact 1.34x ramp DPS)",
		spent_l1 == 10
		and spent_l5 == 7
		and is_equal_approx(dmg_l5, dmg_l1 * laser_lv5.damage_mul)
		and cool_drop_l5 > cool_drop_l1 * 1.25)

	w.deactivate()
	head_target.root.queue_free()
	player.queue_free()
	floor_body.queue_free()
	await _frames(2)


func _make_target(pos: Vector3, box_size: Vector3, max_hp: float) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	var health := Health.new()
	health.max_health = max_hp
	health.team = 1
	root.add_child(health)
	var hitbox := Hitbox.new()
	hitbox.body_part = Hitbox.BodyPart.BODY
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	shape.shape = box
	hitbox.add_child(shape)
	root.add_child(hitbox)
	add_child(root)
	return {"root": root, "health": health, "hitbox": hitbox}


func _has_playing_voice(weapon: Weapon, expected_stream: AudioStream) -> bool:
	for voice in weapon._shot_voices:
		if voice.playing and voice.stream == expected_stream:
			return true
	return false


func _sample_at(wav: AudioStreamWAV, index: int) -> int:
	var raw := wav.data[index * 2] | (wav.data[index * 2 + 1] << 8)
	return raw - 65536 if raw >= 32768 else raw


func _peak(wav: AudioStreamWAV) -> int:
	var peak := 0
	for i in wav.data.size() / 2:
		peak = maxi(peak, absi(_sample_at(wav, i)))
	return peak


func _early_peak(wav: AudioStreamWAV, count: int) -> float:
	var peak := 0.0
	var limit := mini(count, wav.data.size() / 2)
	for i in limit:
		peak = maxf(peak, absf(float(_sample_at(wav, i))))
	return peak


func _flat_sample_count(wav: AudioStreamWAV) -> int:
	var count := 0
	for i in wav.data.size() / 2:
		if absi(_sample_at(wav, i)) >= 32760:
			count += 1
	return count


func _tone_energy(wav: AudioStreamWAV, freq: float) -> float:
	var stride := 4 if wav.stereo else 2
	var count := wav.data.size() / stride
	var w := TAU * freq / float(wav.mix_rate)
	var coeff := 2.0 * cos(w)
	var s1 := 0.0
	var s2 := 0.0
	for i in count:
		var sample := float(_sample_at(wav, i)) if not wav.stereo \
			else 0.5 * float(_sample_at(wav, i * 2) + _sample_at(wav, i * 2 + 1))
		var s0 := sample / 32767.0 + coeff * s1 - s2
		s2 = s1
		s1 = s0
	return sqrt(maxf(s1 * s1 + s2 * s2 - coeff * s1 * s2, 0.0)) / float(count)


func _db(peak: int) -> float:
	return 20.0 * log(float(peak) / 32767.0) / log(10.0)


func _fingerprint(data: PackedByteArray) -> int:
	var value := 2166136261
	for byte in data:
		value = ((value ^ byte) * 16777619) & 0xFFFFFFFF
	return value


func _cleanup_profile(path: String) -> void:
	for suffix in ["", ".bak", ".tmp"]:
		var full := ProjectSettings.globalize_path(path + suffix)
		if FileAccess.file_exists(full):
			DirAccess.remove_absolute(full)


func _frames(count: int = 2) -> void:
	for _i in count:
		await get_tree().process_frame


func _physics_frames(count: int = 2) -> void:
	for _i in count:
		await get_tree().physics_frame


func _check(label: String, ok: bool) -> bool:
	_checks += 1
	if ok:
		print("PASS %s" % label)
	else:
		_failures += 1
		printerr("FAIL %s" % label)
	return ok
