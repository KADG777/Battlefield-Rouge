extends Node
## Regression & quantitative verification test for the 5-weapon gunfeel & stereo
## hybrid audio overhaul:
##   godot --headless --path . res://tests/gunfeel_audio_overhaul_test.tscn

var _failures := 0


func _ready() -> void:
	await _run()
	print("%s (%d failed)" % ["ALL PASSED" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _run() -> void:
	_test_audio_buses()
	_test_stereo_hybrid_weapons()
	_test_four_layer_hit_cues()
	_test_two_stage_view_spring()
	await _test_live_weapon_and_ducking()


func _test_audio_buses() -> void:
	print("== 5-bus layout & Master limiter")
	for bus_name: StringName in [&"Master", &"Music", &"WeaponDry", &"WeaponTail", &"HitFeedback", &"WorldSFX"]:
		_check("bus '%s' exists" % String(bus_name), AudioServer.get_bus_index(bus_name) >= 0)
	var has_limiter := false
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectLimiter:
			has_limiter = true
	_check("Master bus has AudioEffectLimiter", has_limiter)


func _test_stereo_hybrid_weapons() -> void:
	print("== stereo hybrid weapons, 4-variant round-robin, continuous laser & spindown")
	for kind: String in ["gun_pistol", "gun_pistol_fan", "gun_rifle", "gun_shotgun", "gun_gatling"]:
		var variants := ProceduralAudio.generate_variants(kind, 4)
		_check("%s generates 4 variants" % kind, variants.size() == 4)
		var v0 := variants[0]
		var st := _stereo_width(v0)
		var pk_ms := _peak_time_ms(v0)
		_check("%s is stereo (width=%.2f >= 0.25) and fast-attack (t_pk=%.2fms <= 6ms)"
			% [kind, st, pk_ms], v0.stereo and st >= 0.25 and pk_ms <= 6.0)
		_check("%s variants v0..v3 are distinct waveforms" % kind,
			v0.data != variants[1].data and variants[1].data != variants[2].data and variants[2].data != variants[3].data)

	var laser_base := ProceduralAudio.generate("gun_laser")
	var laser_shim := ProceduralAudio.generate("laser_loop_shimmer")
	var laser_harm := ProceduralAudio.generate("laser_loop_harmonic")
	var laser_ign := ProceduralAudio.generate("laser_ignite")
	_check("laser 3-layer loops are seamless stereo LOOP_FORWARD streams",
		laser_base.stereo and laser_base.loop_mode == AudioStreamWAV.LOOP_FORWARD
		and laser_shim.stereo and laser_shim.loop_mode == AudioStreamWAV.LOOP_FORWARD
		and laser_harm.stereo and laser_harm.loop_mode == AudioStreamWAV.LOOP_FORWARD
		and laser_ign.stereo and laser_ign.get_length() > 0.08)

	var spin := ProceduralAudio.generate("gatling_spin_loop")
	var spindown := ProceduralAudio.generate("gatling_spindown")
	_check("gatling spin loop & spindown brake are stereo",
		spin.stereo and spin.loop_mode == AudioStreamWAV.LOOP_FORWARD
		and spindown.stereo and spindown.get_length() > 0.25)


func _test_four_layer_hit_cues() -> void:
	print("== 4-layer zero-latency hit/shield/headshot/kill cues")
	for kind: String in ["hit_body_crisp", "hit_shield_crack", "hit_head_dink", "hit_kill", "hit_kill_head"]:
		var wav := ProceduralAudio.generate(kind)
		var pk_ms := _peak_time_ms(wav)
		_check("%s is stereo with fast peak (%.2f ms <= 8 ms)" % [kind, pk_ms],
			wav.stereo and pk_ms <= 8.0)


func _test_two_stage_view_spring() -> void:
	print("== two-stage ViewSpring delayed wrist-torque impulse")
	var sp := ViewSpring.new()
	sp.stiffness = 480.0
	sp.damping = 27.0
	sp.rot_stiffness = 195.0
	sp.rot_damping = 17.5
	sp.kick_two_stage(Vector3(0.0, 0.0, 0.055), Vector3(1.38, 0.0, 0.7), Vector3(435.0, 0.0, 145.0), 0.022, Vector3(0.0, 0.0, 0.65))
	var f0_pitch := sp.rotation.x
	var f0_z := sp.position.z
	var peak_pitch := f0_pitch
	var peak_ms := 0.0
	for i in 120:
		sp.step(1.0 / 60.0)
		if sp.rotation.x > peak_pitch:
			peak_pitch = sp.rotation.x
			peak_ms = float(i + 1) * (1000.0 / 60.0)
	_check("pistol two-stage kicks Z immediately (%.3fm) then whips pitch from %.1f deg to %.1f deg at %.0fms"
		% [f0_z, f0_pitch, peak_pitch, peak_ms],
		f0_z > 0.05 and peak_pitch >= 13.0 and peak_pitch <= 20.0 and peak_ms >= 30.0)
	for _i in 180:
		sp.step(1.0 / 60.0)
	_check("two-stage ViewSpring settles cleanly back to rest", sp.is_at_rest())


func _test_live_weapon_and_ducking() -> void:
	print("== live laser harmonic climb, low-ammo ascending pitch, & WeaponDry ducking")
	var w := Weapon.new()
	w.data = load("res://weapons/rifle/rifle.tres") as WeaponData
	add_child(w)
	await get_tree().process_frame
	w.ammo = 8
	w._play_low_ammo_if_needed()
	var p_hi := w._low_ammo_voice.pitch_scale
	w.ammo = 1
	w._play_low_ammo_if_needed()
	var p_last := w._low_ammo_voice.pitch_scale
	_check("rifle low-ammo pitch ascends over last 25%% (8rds=%.2f -> 1rd=%.2f)" % [p_hi, p_last],
		p_last > p_hi + 0.25)

	w.data = load("res://weapons/laser/laser.tres") as WeaponData
	w.sync_audio_and_spring_for_data()
	w.beam_heat = 0.05
	w._update_beam_audio(0.016, false)
	var pitch_cold := w._beam_harm_voice.pitch_scale
	w.beam_heat = 0.95
	for _i in 12:
		w._update_beam_audio(0.05, true)
	var pitch_hot := w._beam_harm_voice.pitch_scale
	_check("laser 3-layer audio climbs strongly with heat & target lock (%.2f -> %.2f)"
		% [pitch_cold, pitch_hot],
		w._beam_shimmer_voice.playing and w._beam_harm_voice.playing and pitch_hot > pitch_cold + 0.40)
	w.deactivate()
	_check("weapon.deactivate silences all continuous beam voices",
		not w._beam_shimmer_voice.playing and not w._beam_harm_voice.playing)
	w.queue_free()

	# Verify WeaponDry ducking & clean restore.
	var dry_idx := AudioServer.get_bus_index(&"WeaponDry")
	var fb := CombatFeedbackLayer.new()
	add_child(fb)
	fb._duck_weapon_bus(-3.8, 0.08)
	var ducked_db := AudioServer.get_bus_volume_db(dry_idx) if dry_idx >= 0 else 0.0
	fb._step_weapon_duck(0.12)
	var restored_db := AudioServer.get_bus_volume_db(dry_idx) if dry_idx >= 0 else 0.0
	_check("WeaponDry ducks on kill (%.1f dB) and restores to 0.0 dB (%.1f dB)" % [ducked_db, restored_db],
		dry_idx >= 0 and ducked_db <= -3.0 and absf(restored_db) < 0.05)
	fb.queue_free()
	await get_tree().process_frame


func _stereo_width(wav: AudioStreamWAV) -> float:
	if not wav.stereo:
		return 0.0
	var frames := wav.data.size() / 4
	var mid_sq := 0.0
	var side_sq := 0.0
	var raw := wav.data
	for i in frames:
		var off := i * 4
		var l := raw[off] | (raw[off + 1] << 8)
		if l >= 32768:
			l -= 65536
		var r := raw[off + 2] | (raw[off + 3] << 8)
		if r >= 32768:
			r -= 65536
		var mid := 0.5 * float(l + r)
		var side := float(l - r)
		mid_sq += mid * mid
		side_sq += side * side
	return sqrt(side_sq / maxf(mid_sq, 1.0))


func _peak_time_ms(wav: AudioStreamWAV) -> float:
	var stride := 4 if wav.stereo else 2
	var frames := mini(wav.data.size() / stride, int(0.06 * float(wav.mix_rate)))
	var peak := 0
	var peak_i := 0
	var raw := wav.data
	for i in frames:
		var off := i * stride
		var l := raw[off] | (raw[off + 1] << 8)
		if l >= 32768:
			l -= 65536
		var v := absi(l)
		if wav.stereo:
			var r := raw[off + 2] | (raw[off + 3] << 8)
			if r >= 32768:
				r -= 65536
			v = (v + absi(r)) / 2
		if v > peak:
			peak = v
			peak_i = i
	return float(peak_i) / float(wav.mix_rate) * 1000.0


func _check(label: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  [%s] %s" % ["ok" if ok else "FAIL", label])
