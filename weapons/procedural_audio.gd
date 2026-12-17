class_name ProceduralAudio
extends RefCounted
## Original, license-free procedural SFX generated at runtime as 16-bit PCM.
## Ported from origin/sheji/systems/procedural_audio.gd (MIT).

const SAMPLE_RATE := 44100
## The one-pole coefficients below (0.65, 0.45, 0.24, 0.07, ...) were dialled in
## while this synth ran at 22050 Hz. `_legacy_alpha` re-derives them for the
## current rate, so their cutoff frequencies stay where the ear expects them
## instead of doubling along with the sample rate.
const LEGACY_SAMPLE_RATE := 22050
## Gunshots: hyper-crisp sub-millisecond transient attack preserves real ballistic
## snap while preventing DC step clicks.
const CRACK_ATTACK := 0.00025
const CRACK_LOWPASS := 0.82
## Black-crystal mineral transient: a 3.0-7.4 kHz noise band plus short
## inharmonic obsidian-facet partials on top of the physical punch.
const MINERAL_LOW := 3000.0
const MINERAL_HIGH := 7400.0
const MINERAL_ATTACK := 0.0002
const MINERAL_PARTIALS := [3320.0, 4150.0, 5300.0, 6620.0]
const MINERAL_PARTIAL_GAINS := [0.42, 0.36, 0.28, 0.32]
## Asymmetric stereo early reflections (seconds, gain) for natural chamber width.
const GUN_TAPS_L := [[0.013, 0.28], [0.029, 0.21], [0.053, 0.16], [0.087, 0.12], [0.131, 0.09], [0.172, 0.07]]
const GUN_TAPS_R := [[0.017, 0.27], [0.035, 0.20], [0.062, 0.15], [0.097, 0.12], [0.146, 0.09], [0.189, 0.07]]
const GUN_MASTER_ATTACK := 0.00025
const SHOT_VARIANT_COUNT := 4
## Every generated impact peaks here, so swapping sounds does not jump in level.
const PEAK_TARGET_DB := -3.0
const COMMON_KINDS := [
	"gun_pistol", "enemy_shot", "hit_kill", "hit_kill_head", "hit_tink",
	"brittle_glass", "player_hurt", "player_hurt_heavy", "heartbeat", "dry",
	"hit_flesh", "hit_metal", "melee_swing", "melee_hit", "dash",
	"clock_hit", "clock_perfect", "clock_break", "shockwave",
	"hit_block", "pistol_low_ammo",
]
const FEEDBACK_KINDS := [
	"low_hp_alert", "elite_blink",
]
const ARSENAL_KINDS := [
	"gun_pistol", "gun_pistol_fan", "gun_rifle", "gun_shotgun",
	"gun_gatling", "gatling_spin_loop", "gatling_spindown",
	"gun_laser", "laser_ignite", "laser_loop_sub", "laser_loop_shimmer",
	"laser_loop_harmonic", "laser_overheat_vent",
	"hit_body_crisp", "hit_shield_crack", "hit_head_dink",
]
const TRANSIENT_PATHS := {
	"ballistic_pistol": "res://assets/audio/transients/ballistic_pistol.wav",
	"ballistic_rifle": "res://assets/audio/transients/ballistic_rifle.wav",
	"ballistic_shotgun": "res://assets/audio/transients/ballistic_shotgun.wav",
	"ballistic_gatling": "res://assets/audio/transients/ballistic_gatling.wav",
	"mech_slide": "res://assets/audio/transients/mech_slide.wav",
	"mech_bolt": "res://assets/audio/transients/mech_bolt.wav",
	"mech_pump": "res://assets/audio/transients/mech_pump.wav",
}
const GUNSHOT_PROFILES := {
	"enemy_shot": {
		"duration": 0.34, "seed": 11, "stereo": false,
		"thump_from": 150.0, "thump_to": 58.0, "thump_decay": 30.0, "thump_amp": 0.72,
		"crack_decay": 110.0, "crack_amp": 0.38,
		"body_decay": 22.0, "body_amp": 0.82, "body_lp": 0.24,
		"tail_decay": 9.0, "tail_amp": 0.16, "tail_lp": 0.07,
	},
	"gun_pistol": {
		"duration": 0.46, "seed": 14, "stereo": true,
		"transient": "ballistic_pistol", "transient_amp": 0.96,
		"mech": "mech_slide", "mech_delay": 0.032, "mech_amp": 0.38, "mech_pan": 0.22,
		"thump_from": 142.0, "thump_to": 48.0, "thump_decay": 19.0, "thump_amp": 0.80,
		"crack_decay": 100.0, "crack_amp": 0.82,
		"body_decay": 18.0, "body_amp": 0.66, "body_lp": 0.29,
		"tail_decay": 4.2, "tail_amp": 0.60, "tail_lp": 0.11, "tail_stereo": 0.66,
		"mineral_amp": 0.84, "mineral_decay": 82.0, "drive": 1.18,
	},
	"gun_pistol_fan": {
		"duration": 0.30, "seed": 15, "stereo": true,
		"transient": "ballistic_pistol", "transient_amp": 0.98,
		"mech": "mech_bolt", "mech_delay": 0.022, "mech_amp": 0.36, "mech_pan": -0.20,
		"thump_from": 162.0, "thump_to": 54.0, "thump_decay": 28.0, "thump_amp": 0.74,
		"crack_decay": 130.0, "crack_amp": 0.86,
		"body_decay": 28.0, "body_amp": 0.56, "body_lp": 0.34,
		"tail_decay": 7.8, "tail_amp": 0.38, "tail_lp": 0.11, "tail_stereo": 0.58,
		"mineral_amp": 0.72, "mineral_decay": 110.0, "drive": 1.15,
	},
	"gun_rifle": {
		"duration": 0.42, "seed": 16, "stereo": true,
		"transient": "ballistic_rifle", "transient_amp": 1.12,
		"mech": "mech_slide", "mech_delay": 0.020, "mech_amp": 0.42, "mech_pan": 0.24,
		"thump_from": 168.0, "thump_to": 58.0, "thump_decay": 26.0, "thump_amp": 0.64,
		"crack_decay": 122.0, "crack_amp": 1.42,
		"body_decay": 24.0, "body_amp": 0.52, "body_lp": 0.33, "mud_cut": 0.50,
		"tail_decay": 4.9, "tail_amp": 0.56, "tail_lp": 0.12, "tail_stereo": 0.58,
		"mineral_amp": 0.88, "mineral_decay": 102.0, "drive": 1.12,
	},
	"gun_shotgun": {
		"duration": 0.56, "seed": 17, "stereo": true,
		"transient": "ballistic_shotgun", "transient_amp": 1.18,
		"mech": "mech_pump", "mech_delay": 0.052, "mech_amp": 0.48, "mech_pan": -0.25,
		"thump_from": 124.0, "thump_to": 36.0, "thump_decay": 11.5, "thump_amp": 1.05,
		"crack_decay": 60.0, "crack_amp": 1.10,
		"body_decay": 12.0, "body_amp": 0.90, "body_lp": 0.24,
		"tail_decay": 3.4, "tail_amp": 0.70, "tail_lp": 0.10, "tail_stereo": 0.68,
		"mineral_amp": 0.78, "mineral_decay": 55.0, "drive": 1.22,
	},
	"gun_gatling": {
		"duration": 0.31, "seed": 18, "stereo": true,
		"transient": "ballistic_gatling", "transient_amp": 1.05,
		"mech": "mech_bolt", "mech_delay": 0.015, "mech_amp": 0.42, "mech_pan": 0.20,
		"thump_from": 132.0, "thump_to": 50.0, "thump_decay": 28.0, "thump_amp": 0.96,
		"crack_decay": 145.0, "crack_amp": 1.25,
		"body_decay": 32.0, "body_amp": 0.42, "body_lp": 0.28, "mud_cut": 0.74,
		"tail_decay": 7.5, "tail_amp": 0.42, "tail_lp": 0.11, "tail_stereo": 0.56,
		"mineral_amp": 0.64, "mineral_decay": 130.0, "drive": 1.16,
	},
}
static var _cache: Dictionary = {}
static var _variant_cache: Dictionary = {}
static var _transient_cache: Dictionary = {}


static func prepare_common() -> void:
	for kind in COMMON_KINDS:
		generate(kind)
	for kind in FEEDBACK_KINDS:
		generate(kind)


static func prepare_arsenal() -> void:
	for kind in ARSENAL_KINDS:
		generate(kind)
		if GUNSHOT_PROFILES.has(kind) and bool(GUNSHOT_PROFILES[kind].get("stereo", false)):
			generate_variants(kind, SHOT_VARIANT_COUNT)


static func generate(kind: String) -> AudioStreamWAV:
	if _cache.has(kind):
		return _cache[kind] as AudioStreamWAV
	var stream := _generate_uncached(kind)
	_cache[kind] = stream
	return stream


static func generate_variants(kind: String, count := SHOT_VARIANT_COUNT) -> Array[AudioStreamWAV]:
	var safe_count := maxi(count, 1)
	var key := "%s#%d" % [kind, safe_count]
	if _variant_cache.has(key):
		return _variant_cache[key] as Array[AudioStreamWAV]
	var out: Array[AudioStreamWAV] = []
	for i in safe_count:
		if i == 0:
			out.append(generate(kind))
		elif GUNSHOT_PROFILES.has(kind):
			out.append(_layered_gunshot(GUNSHOT_PROFILES[kind], i))
		else:
			out.append(generate(kind))
	_variant_cache[key] = out
	return out


static func _load_transient_pcm(name: String) -> PackedFloat32Array:
	if name.is_empty():
		return PackedFloat32Array()
	if _transient_cache.has(name):
		return _transient_cache[name] as PackedFloat32Array
	var path: String = str(TRANSIENT_PATHS.get(name, ""))
	var samples := PackedFloat32Array()
	if not path.is_empty() and ResourceLoader.exists(path):
		var wav := ResourceLoader.load(path) as AudioStreamWAV
		if wav != null and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.data.size() >= 2:
			var raw := wav.data
			var stride := 4 if wav.stereo else 2
			var count := raw.size() / stride
			samples.resize(count)
			for i in count:
				var off := i * stride
				var lo := int(raw[off])
				var hi := int(raw[off + 1])
				var v := lo | (hi << 8)
				if v >= 32768:
					v -= 65536
				samples[i] = float(v) / 32768.0
	_transient_cache[name] = samples
	return samples


static func _generate_uncached(kind: String) -> AudioStreamWAV:
	if GUNSHOT_PROFILES.has(kind):
		return _layered_gunshot(GUNSHOT_PROFILES[kind], 0)
	match kind:
		"gun_laser":
			return _laser_beam_pulse()
		"laser_ignite":
			return _laser_ignite()
		"laser_loop_sub":
			return _laser_loop_sub()
		"laser_loop_shimmer":
			return _laser_loop_shimmer()
		"laser_loop_harmonic":
			return _laser_loop_harmonic()
		"gatling_spin_loop":
			return _gatling_spin_loop()
		"gatling_spindown":
			return _gatling_spindown()
		"laser_overheat_vent":
			return _laser_overheat_vent()
		"hit_body_crisp":
			return _hit_body_crisp()
		"hit_shield_crack":
			return _hit_shield_crack()
		"hit_head_dink":
			return _hit_head_dink()
		"hit_kill":
			return _kill_confirm(false)
		"hit_kill_head":
			return _kill_confirm(true)
		"hit_tink":
			return _ping(0.16, [2900.0, 4300.0], 30.0)
		"brittle_glass":
			return _ping(0.24, [2700.0, 4250.0, 6150.0, 8310.0], 18.0)
		# Taking a hit: chest punch layered with a sharp obsidian-crystal fracture
		# snap so hurt cues cut cleanly through gunshots. Heavy rings deeper & longer.
		"player_hurt":
			return _hurt_thump(0.19, 175.0, 56.0, 22.0, 0.65, 31, false)
		"player_hurt_heavy":
			return _hurt_thump(0.32, 124.0, 38.0, 13.5, 0.92, 32, true)
		"heartbeat":
			return _heartbeat()
		"low_hp_alert":
			return _low_hp_alert()
		"elite_blink":
			return _elite_blink()
		"dry":
			return _click_sequence([0.0], 0.04)
		"hit_flesh":
			return _noise_burst(0.06, 42.0, 0.4, 0.1)
		"hit_metal":
			return _noise_burst(0.09, 46.0, 0.5, 0.1)
		"melee_swing":
			return _knife_swing(0.22, 0.38, 0.55, 0.24)
		"melee_hit":
			return _knife_hit(0.15, 0.6)
		"hit_block":
			return _shield_block()
		"pistol_low_ammo":
			return _low_ammo_cue()
		"dash":
			return _knife_swing(0.24, 0.55, 0.6, 0.18)
		"clock_hit":
			return _clock_thud(false)
		"clock_perfect":
			return _clock_thud(true)
		"clock_break":
			return _clock_break()
		"shockwave":
			return _noise_burst(0.55, 6.0, 1.0, 0.08)
	return _noise_burst(0.1, 30.0, 0.5, 0.15)


## One-pole low-pass coefficient for `cutoff_hz` at the current mix rate.
static func _alpha(cutoff_hz: float) -> float:
	return 1.0 - exp(-TAU * cutoff_hz / SAMPLE_RATE)


## Translate a coefficient tuned at LEGACY_SAMPLE_RATE into the current rate by
## way of its cutoff frequency. Same RC time constant, same tone.
static func _legacy_alpha(alpha_at_legacy: float) -> float:
	return _alpha(-log(1.0 - alpha_at_legacy) * LEGACY_SAMPLE_RATE / TAU)


static func _noise_burst(duration: float, decay: float, amp: float, lp_factor: float) -> AudioStreamWAV:
	var sample_count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712
	var lp_alpha := _legacy_alpha(lp_factor)
	var lowpass := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var envelope := exp(-t * decay)
		var white := rng.randf_range(-1.0, 1.0)
		lowpass += (white - lowpass) * lp_alpha
		var value := int(clampf(lowpass * amp * envelope, -1.0, 1.0) * 32767.0) & 0xFFFF
		data[i * 2] = value & 0xFF
		data[i * 2 + 1] = (value >> 8) & 0xFF
	return _make_wav(data)


## One gunshot out of four layers plus a few early reflections, soft-clipped
## and normalised to PEAK_TARGET_DB:
##  - thump: a sine falling from `thump_from` to `thump_to` Hz (the chest punch),
##  - crack: high-passed noise run through a low-pass with a short attack, so it
## Hybrid ballistic + obsidian-crystal gunshot:
##  - CC0 live-firearm dry transient (0-85 ms) for chaotic supersonic snap,
##  - tight sub-bass chest punch with optional 180-450 Hz mud carve,
##  - obsidian-crystal inharmonic modal sparkle (3.0-7.4 kHz),
##  - delayed CC0 mechanical slide/bolt/pump action (15-55 ms),
##  - asymmetric stereo early reflections + diffuse chamber tail (300-540 ms).
## Uses its own seeded generator, never the global one.
static func _layered_gunshot(p: Dictionary, variant_idx := 0) -> AudioStreamWAV:
	var sample_count := int(float(p.duration) * SAMPLE_RATE)
	var is_stereo := bool(p.get("stereo", false))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + int(p.seed) + variant_idx * 97
	var v_pitch: float = [1.0, 1.038, 0.964, 1.018][variant_idx % 4]
	var v_modal: float = [1.0, 1.046, 0.958, 1.026][variant_idx % 4]
	var v_tail_gain: float = [1.0, 1.09, 0.91, 1.04][variant_idx % 4]
	var v_lp_tilt: float = [1.0, 1.14, 0.88, 1.06][variant_idx % 4]

	var trans_pcm := _load_transient_pcm(str(p.get("transient", "")))
	var trans_amp := float(p.get("transient_amp", 0.0))
	var mech_pcm := _load_transient_pcm(str(p.get("mech", "")))
	var mech_delay := int(float(p.get("mech_delay", 0.025)) * SAMPLE_RATE)
	var mech_amp := float(p.get("mech_amp", 0.0))
	var mech_pan := float(p.get("mech_pan", 0.0))

	var body_alpha := _legacy_alpha(clampf(float(p.body_lp) * v_lp_tilt, 0.05, 0.85))
	var tail_alpha := _legacy_alpha(clampf(float(p.tail_lp) * v_lp_tilt, 0.03, 0.45))
	var crack_hp_alpha := _legacy_alpha(0.45)
	var crack_lp_alpha := _legacy_alpha(CRACK_LOWPASS)
	var mineral_low_alpha := _alpha(MINERAL_LOW)
	var mineral_high_alpha := _alpha(MINERAL_HIGH)
	var mud_lo_alpha := _alpha(175.0)
	var mud_hi_alpha := _alpha(470.0)
	var mud_cut := float(p.get("mud_cut", 0.0))
	var mineral_amp := float(p.get("mineral_amp", 0.0))
	var mineral_decay := float(p.get("mineral_decay", 140.0))
	var drive := float(p.get("drive", 1.25))
	var tail_stereo := float(p.get("tail_stereo", 0.55))

	var dry := PackedFloat32Array()
	var tail_l := PackedFloat32Array()
	var tail_r := PackedFloat32Array()
	dry.resize(sample_count)
	tail_l.resize(sample_count)
	tail_r.resize(sample_count)

	var body_lp := 0.0
	var tail_lp_l := 0.0
	var tail_lp_r := 0.0
	var crack_lp := 0.0
	var crack_soft := 0.0
	var mineral_low_lp := 0.0
	var mineral_high_lp := 0.0
	var mud_lo_lp := 0.0
	var mud_hi_lp := 0.0
	var phase := 0.0
	var sub_phase := 0.0
	var thump_from := float(p.thump_from) * v_pitch
	var thump_to := float(p.thump_to) * (0.985 + 0.015 * v_pitch)

	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var white_c := rng.randf_range(-1.0, 1.0)
		var white_s := rng.randf_range(-1.0, 1.0)

		# 1. Real CC0 ballistic transient core (linearly resampled by v_pitch).
		var transient := 0.0
		if trans_amp > 0.0 and not trans_pcm.is_empty():
			var fi := float(i) * v_pitch
			var idx0 := int(fi)
			if idx0 < trans_pcm.size() - 1:
				transient = lerpf(trans_pcm[idx0], trans_pcm[idx0 + 1], fi - float(idx0)) * trans_amp

		# 2. Fast-attack chest-punch sub sweep + harmonic weight.
		var freq := lerpf(thump_from, thump_to, 1.0 - exp(-t * 58.0))
		phase += TAU * freq / SAMPLE_RATE
		sub_phase += TAU * (freq * 0.5) / SAMPLE_RATE
		var thump_env := minf(t / 0.0004, 1.0) * exp(-t * float(p.thump_decay))
		var thump := (sin(phase) * 0.86 + sin(sub_phase) * 0.24) * thump_env * float(p.thump_amp)

		# 3. Broadband supersonic crack (0.25 ms snap).
		crack_lp += (white_c - crack_lp) * crack_hp_alpha
		crack_soft += ((white_c - crack_lp) - crack_soft) * crack_lp_alpha
		var crack := crack_soft * minf(t / CRACK_ATTACK, 1.0) * exp(-t * float(p.crack_decay)) * float(p.crack_amp)

		# 4. Mid-blast body with optional cardboard-mud carve (175-470 Hz).
		body_lp += (white_c - body_lp) * body_alpha
		var body_raw := body_lp
		if mud_cut > 0.0:
			mud_lo_lp += (body_raw - mud_lo_lp) * mud_lo_alpha
			mud_hi_lp += (body_raw - mud_hi_lp) * mud_hi_alpha
			var mud_band := mud_hi_lp - mud_lo_lp
			body_raw -= mud_band * mud_cut
		var body := body_raw * minf(t / 0.0005, 1.0) * exp(-t * float(p.body_decay)) * float(p.body_amp) * 1.9

		# 5. Obsidian-crystal non-harmonic modal sparkle.
		mineral_low_lp += (white_c - mineral_low_lp) * mineral_low_alpha
		mineral_high_lp += (white_c - mineral_high_lp) * mineral_high_alpha
		var mineral := 0.0
		if mineral_amp > 0.0:
			var band := mineral_low_lp - mineral_high_lp
			var crystal := band * 0.65
			for k in MINERAL_PARTIALS.size():
				crystal += sin(TAU * float(MINERAL_PARTIALS[k]) * v_modal * t) * float(MINERAL_PARTIAL_GAINS[k])
			mineral = crystal * minf(t / MINERAL_ATTACK, 1.0) * exp(-t * mineral_decay) * mineral_amp

		# Preserve high crest factor on the 0-15 ms transient, saturate body gently.
		var core := transient * 0.72 + crack * 0.68 + mineral * 0.58 + tanh((thump + body) * drive) * 0.85
		dry[i] = core * minf(t / GUN_MASTER_ATTACK, 1.0)

		# 6. Independent L/R diffuse chamber tail bed.
		tail_lp_l += (white_c - tail_lp_l) * tail_alpha
		tail_lp_r += (white_s - tail_lp_r) * tail_alpha
		var tail_env := minf(t / 0.012, 1.0) * exp(-t * float(p.tail_decay)) * float(p.tail_amp) * v_tail_gain * 2.8
		tail_l[i] = tail_lp_l * tail_env
		tail_r[i] = tail_lp_r * tail_env

	if not is_stereo:
		var mono := PackedFloat32Array()
		mono.resize(sample_count)
		for i in sample_count:
			mono[i] = dry[i] + tail_l[i]
		for tap in [[0.023, 0.18], [0.037, 0.11], [0.061, 0.07]]:
			var delay := int(float(tap[0]) * SAMPLE_RATE)
			var gain := float(tap[1])
			for i in range(delay, sample_count):
				mono[i] += dry[i - delay] * gain
		return _make_normalised_wav(mono, PEAK_TARGET_DB)

	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	var mech_l := 1.0 - maxf(mech_pan, 0.0)
	var mech_r := 1.0 + minf(mech_pan, 0.0)
	for i in sample_count:
		var m := 0.0
		if mech_amp > 0.0 and i >= mech_delay and not mech_pcm.is_empty():
			var mi := i - mech_delay
			if mi < mech_pcm.size():
				m = mech_pcm[mi] * mech_amp
		var side_l := tail_l[i] * (0.5 + 0.5 * tail_stereo) + tail_r[i] * (0.5 - 0.5 * tail_stereo)
		var side_r := tail_r[i] * (0.5 + 0.5 * tail_stereo) + tail_l[i] * (0.5 - 0.5 * tail_stereo)
		left[i] = dry[i] + m * mech_l + side_l
		right[i] = dry[i] + m * mech_r + side_r

	# Asymmetric stereo early reflections + cross-feed chamber bloom.
	var tap_jitter := 1.0 + float(variant_idx - 1) * 0.035
	for tap_idx in GUN_TAPS_L.size():
		var d_l := int(float(GUN_TAPS_L[tap_idx][0]) * tap_jitter * SAMPLE_RATE)
		var g_l := float(GUN_TAPS_L[tap_idx][1]) * v_tail_gain
		var d_r := int(float(GUN_TAPS_R[tap_idx][0]) * tap_jitter * SAMPLE_RATE)
		var g_r := float(GUN_TAPS_R[tap_idx][1]) * v_tail_gain
		for i in range(d_l, sample_count):
			left[i] += dry[i - d_l] * g_l
			right[i] += dry[i - d_l] * (g_l * 0.25)
		for i in range(d_r, sample_count):
			right[i] += dry[i - d_r] * g_r
			left[i] += dry[i - d_r] * (g_r * 0.25)

	# Smooth 12 ms tail fade-out so the end of the WAV never clicks.
	var fade_n := mini(int(0.012 * SAMPLE_RATE), sample_count / 6)
	for k in fade_n:
		var w := 0.5 * (1.0 + cos(PI * float(k) / float(fade_n)))
		var idx := sample_count - fade_n + k
		left[idx] *= w
		right[idx] *= w
	return _make_normalised_stereo_wav(left, right, PEAK_TARGET_DB)


## Seamless stereo continuous beam foundation (0.80 s loop): 62.5/125 Hz
## particle-reactor sub-bass + resonant prism core + upper air shimmer.
## Played continuously by Weapon while beaming (zero 10 Hz re-trigger buzz).
static func _laser_beam_pulse() -> AudioStreamWAV:
	var duration := 0.80
	var sample_count := int(duration * SAMPLE_RATE)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 19
	var air_hp := _alpha(3000.0)
	var raw_l := PackedFloat32Array()
	var raw_r := PackedFloat32Array()
	raw_l.resize(sample_count)
	raw_r.resize(sample_count)
	var hp_l := 0.0
	var hp_r := 0.0
	for i in sample_count:
		var wl := rng.randf_range(-1.0, 1.0)
		var wr := rng.randf_range(-1.0, 1.0)
		hp_l += (wl - hp_l) * air_hp
		hp_r += (wr - hp_r) * air_hp
		raw_l[i] = wl - hp_l
		raw_r[i] = wr - hp_r
	var xfade := mini(int(0.05 * SAMPLE_RATE), sample_count / 4)
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var throb_l := 0.88 + 0.12 * sin(TAU * 7.5 * t)
		var throb_r := 0.88 + 0.12 * sin(TAU * 7.5 * t + 1.2)
		var sub := sin(TAU * 62.5 * t) * 0.64 + sin(TAU * 125.0 * t) * 0.26 + sin(TAU * 93.75 * t) * 0.14
		var core := sin(TAU * 250.0 * t) * 0.18 + sin(TAU * 500.0 * t) * 0.12
		var al := raw_l[i]
		var ar := raw_r[i]
		if i < xfade:
			var b := float(i) / float(xfade)
			al = lerpf(raw_l[sample_count - xfade + i], al, b)
			ar = lerpf(raw_r[sample_count - xfade + i], ar, b)
		left[i] = tanh((sub + core + al * 0.28) * throb_l * 1.15)
		right[i] = tanh((sub + core + ar * 0.28) * throb_r * 1.15)
	var stream := _make_normalised_stereo_wav(left, right, -4.0)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = sample_count
	return stream


## Crisp stereo prism-focus ignition snap played when the laser starts firing.
static func _laser_ignite() -> AudioStreamWAV:
	var duration := 0.12
	var sample_count := int(duration * SAMPLE_RATE)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 119
	var phase := 0.0
	var hp_a := _alpha(2800.0)
	var lp_l := 0.0
	var lp_r := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var p := clampf(t / duration, 0.0, 1.0)
		var freq := lerpf(240.0, 1120.0, pow(p, 0.55))
		phase += TAU * freq / SAMPLE_RATE
		var snap_env := minf(t / 0.0005, 1.0) * exp(-t * 28.0)
		var sub := sin(TAU * 78.0 * t) * exp(-t * 22.0) * 0.72
		var chirp := (sin(phase) * 0.45 + sin(phase * 2.0) * 0.25) * snap_env
		var wl := rng.randf_range(-1.0, 1.0)
		var wr := rng.randf_range(-1.0, 1.0)
		lp_l += (wl - lp_l) * hp_a
		lp_r += (wr - lp_r) * hp_a
		var air_l := (wl - lp_l) * exp(-t * 36.0) * 0.55
		var air_r := (wr - lp_r) * exp(-t * 36.0) * 0.55
		left[i] = tanh((sub + chirp + air_l) * 1.2)
		right[i] = tanh((sub + chirp + air_r) * 1.2)
	return _make_normalised_stereo_wav(left, right, -2.5)


## Laser Layer 1 (0.80 s seamless stereo loop): 62/124 Hz particle-reactor sub-bass bed.
static func _laser_loop_sub() -> AudioStreamWAV:
	var duration := 0.80
	var sample_count := int(duration * SAMPLE_RATE)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		# Exact integer cycles in 0.80 s (62.5 Hz = 50 cycles, 125 Hz = 100, 7.5 Hz = 6).
		var throb_l := 0.86 + 0.14 * sin(TAU * 7.5 * t)
		var throb_r := 0.86 + 0.14 * sin(TAU * 7.5 * t + 1.15)
		var fund := sin(TAU * 62.5 * t) * 0.68 + sin(TAU * 125.0 * t) * 0.28 + sin(TAU * 93.75 * t) * 0.16
		var grit := sin(TAU * 187.5 * t) * 0.08
		left[i] = tanh((fund + grit) * throb_l * 1.15)
		right[i] = tanh((fund - grit) * throb_r * 1.15)
	var stream := _make_normalised_stereo_wav(left, right, -4.5)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = sample_count
	return stream


## Laser Layer 2 (0.80 s seamless stereo loop): wide 2.6-13 kHz crystal plasma refraction air.
static func _laser_loop_shimmer() -> AudioStreamWAV:
	var duration := 0.80
	var sample_count := int(duration * SAMPLE_RATE)
	var raw_l := PackedFloat32Array()
	var raw_r := PackedFloat32Array()
	raw_l.resize(sample_count)
	raw_r.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 121
	var hp_a := _alpha(2600.0)
	var lp_a := _alpha(12800.0)
	var h_l := 0.0
	var l_l := 0.0
	var h_r := 0.0
	var l_r := 0.0
	for i in sample_count:
		var wl := rng.randf_range(-1.0, 1.0)
		var wr := rng.randf_range(-1.0, 1.0)
		h_l += (wl - h_l) * hp_a
		l_l += ((wl - h_l) - l_l) * lp_a
		h_r += (wr - h_r) * hp_a
		l_r += ((wr - h_r) - l_r) * lp_a
		raw_l[i] = l_l
		raw_r[i] = l_r
	var xfade := mini(int(0.06 * SAMPLE_RATE), sample_count / 4)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var sl := raw_l[i]
		var sr := raw_r[i]
		if i < xfade:
			var b := float(i) / float(xfade)
			sl = lerpf(raw_l[sample_count - xfade + i], sl, b)
			sr = lerpf(raw_r[sample_count - xfade + i], sr, b)
		var mod_l := 0.80 + 0.20 * sin(TAU * 12.5 * t)
		var mod_r := 0.80 + 0.20 * sin(TAU * 12.5 * t + 1.8)
		var glint := sin(TAU * 4150.0 * t) * 0.09 + sin(TAU * 6625.0 * t) * 0.06
		left[i] = tanh((sl * 1.45 + glint) * mod_l)
		right[i] = tanh((sr * 1.45 - glint) * mod_r)
	var stream := _make_normalised_stereo_wav(left, right, -6.0)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = sample_count
	return stream


## Laser Layer 3 (0.80 s seamless stereo loop): pitched resonant prism chord whose
## pitch_scale and gain climb strongly as beam_ramp and target-lock build up.
static func _laser_loop_harmonic() -> AudioStreamWAV:
	var duration := 0.80
	var sample_count := int(duration * SAMPLE_RATE)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		# Exact integer cycles in 0.80 s for zero-click seamless loop.
		var c1 := sin(TAU * 250.0 * t) * 0.40 + sin(TAU * 500.0 * t) * 0.28
		var c2 := sin(TAU * 750.0 * t) * 0.16 + sin(TAU * 1500.0 * t) * 0.12
		var prism_l := sin(TAU * 2250.0 * t) * 0.10 + sin(TAU * 3375.0 * t) * 0.07
		var prism_r := sin(TAU * 2252.5 * t) * 0.10 + sin(TAU * 3377.5 * t) * 0.07
		var pulse := 0.90 + 0.10 * sin(TAU * 15.0 * t)
		left[i] = tanh((c1 + c2 + prism_l) * pulse * 1.1)
		right[i] = tanh((c1 + c2 + prism_r) * pulse * 1.1)
	var stream := _make_normalised_stereo_wav(left, right, -5.0)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = sample_count
	return stream


## Seamless stereo rotary crystal motor + metallic gear whine (0.40 s).
static func _gatling_spin_loop() -> AudioStreamWAV:
	var duration := 0.40
	var sample_count := int(duration * SAMPLE_RATE)
	var raw_l := PackedFloat32Array()
	var raw_r := PackedFloat32Array()
	raw_l.resize(sample_count)
	raw_r.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 39
	var lp_a := _alpha(1400.0)
	var hp_a := _alpha(2200.0)
	var lp_l := 0.0
	var lp_r := 0.0
	var hp_l := 0.0
	var hp_r := 0.0
	for i in sample_count:
		var wl := rng.randf_range(-1.0, 1.0)
		var wr := rng.randf_range(-1.0, 1.0)
		lp_l += (wl - lp_l) * lp_a
		lp_r += (wr - lp_r) * lp_a
		hp_l += (wl - hp_l) * hp_a
		hp_r += (wr - hp_r) * hp_a
		raw_l[i] = lp_l * 0.55 + (wl - hp_l) * 0.45
		raw_r[i] = lp_r * 0.55 + (wr - hp_r) * 0.45
	var xfade := mini(int(0.04 * SAMPLE_RATE), sample_count / 4)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var bear_l := raw_l[i]
		var bear_r := raw_r[i]
		if i < xfade:
			var blend := float(i) / float(xfade)
			bear_l = lerpf(raw_l[sample_count - xfade + i], bear_l, blend)
			bear_r = lerpf(raw_r[sample_count - xfade + i], bear_r, blend)
		var rotor_pulse := 0.78 + 0.22 * sin(TAU * 15.0 * t)
		var pawl := pow(maxf(sin(TAU * 30.0 * t), 0.0), 12.0) * 0.34
		var motor_fund := sin(TAU * 75.0 * t) * 0.44 + sin(TAU * 150.0 * t) * 0.24
		var gear_whine_l := sin(TAU * 1950.0 * t) * 0.18 + sin(TAU * 3450.0 * t) * 0.12 + sin(TAU * 5100.0 * t) * 0.07
		var gear_whine_r := sin(TAU * 1955.0 * t) * 0.18 + sin(TAU * 3455.0 * t) * 0.12 + sin(TAU * 5105.0 * t) * 0.07
		left[i] = tanh((motor_fund + gear_whine_l + bear_l * 0.36 + pawl) * rotor_pulse * 1.15)
		right[i] = tanh((motor_fund + gear_whine_r + bear_r * 0.36 - pawl * 0.6) * rotor_pulse * 1.15)
	var stream := _make_normalised_stereo_wav(left, right, -5.5)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = sample_count
	return stream


## Gatling stop-fire inertia brake + thermal crystal vent hiss (0.38 s stereo).
static func _gatling_spindown() -> AudioStreamWAV:
	var duration := 0.38
	var sample_count := int(duration * SAMPLE_RATE)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 139
	var mech := _load_transient_pcm("mech_bolt")
	var hp_a := _alpha(2200.0)
	var hp_l := 0.0
	var hp_r := 0.0
	var ph_lo := 0.0
	var ph_hi := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var p := clampf(t / duration, 0.0, 1.0)
		var env := minf(t / 0.005, 1.0) * pow(1.0 - p, 1.35)
		ph_lo += TAU * lerpf(165.0, 42.0, pow(p, 0.7)) / SAMPLE_RATE
		ph_hi += TAU * lerpf(3200.0, 640.0, pow(p, 0.65)) / SAMPLE_RATE
		var motor := sin(ph_lo) * 0.42 + (sin(ph_hi) * 0.24 + sin(ph_hi * 1.5) * 0.12)
		var wl := rng.randf_range(-1.0, 1.0)
		var wr := rng.randf_range(-1.0, 1.0)
		hp_l += (wl - hp_l) * hp_a
		hp_r += (wr - hp_r) * hp_a
		var hiss_l := (wl - hp_l) * 0.38
		var hiss_r := (wr - hp_r) * 0.38
		var click := mech[i] * 0.42 if i < mech.size() else 0.0
		left[i] = tanh((motor + hiss_l + click) * env * 1.2)
		right[i] = tanh((motor + hiss_r + click * 0.7) * env * 1.2)
	return _make_normalised_stereo_wav(left, right, -4.5)


## Prism laser thermal vent: high-pressure filtered steam hiss paired with a
## descending resonant crystal chime sweep (1550 Hz -> 360 Hz, 0.65 s).
static func _laser_overheat_vent() -> AudioStreamWAV:
	var duration := 0.65
	var sample_count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 37
	var hiss_low_alpha := _alpha(1800.0)
	var hiss_high_alpha := _alpha(6500.0)
	var hiss_low_lp := 0.0
	var hiss_high_lp := 0.0
	var chime_phase := 0.0
	var chime_overtone_phase := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var progress := clampf(t / duration, 0.0, 1.0)
		var attack := minf(t / 0.008, 1.0)
		var release := clampf((duration - t) / 0.08, 0.0, 1.0)
		var white := rng.randf_range(-1.0, 1.0)
		hiss_low_lp += (white - hiss_low_lp) * hiss_low_alpha
		hiss_high_lp += (white - hiss_high_lp) * hiss_high_alpha
		var hiss_band := hiss_low_lp - hiss_high_lp
		var hiss_env := attack * exp(-t * 4.2) * (0.85 + 0.15 * sin(TAU * 28.0 * t))
		var hiss := hiss_band * hiss_env * 0.92
		var freq := lerpf(1550.0, 360.0, pow(progress, 0.72))
		chime_phase += TAU * freq / SAMPLE_RATE
		chime_overtone_phase += TAU * (freq * 2.02) / SAMPLE_RATE
		var chime_env := attack * exp(-t * 5.8)
		var chime := (sin(chime_phase) * 0.56 + sin(chime_overtone_phase) * 0.24 \
			+ sin(chime_phase * 2.76) * 0.12) * chime_env
		samples[i] = tanh((hiss + chime) * 1.35) * release
	return _make_normalised_wav(samples, PEAK_TARGET_DB)


## Layer 1 Hit Feedback (Body): zero-latency (<0.8 ms peak) tactile tick +
## tight 130 Hz micro-punch + subtle 4.1 kHz crystal touch. Replaces the 30.5 ms
## lagged legacy hit_body.ogg.
static func _hit_body_crisp() -> AudioStreamWAV:
	var duration := 0.11
	var sample_count := int(duration * SAMPLE_RATE)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 201
	var hp_a := _alpha(1500.0)
	var lp_a := _alpha(5200.0)
	var hp_l := 0.0
	var lp_l := 0.0
	var hp_r := 0.0
	var lp_r := 0.0
	var phase := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var att := minf(t / 0.00025, 1.0)
		phase += TAU * lerpf(155.0, 62.0, 1.0 - exp(-t * 55.0)) / SAMPLE_RATE
		var thud := sin(phase) * exp(-t * 42.0) * 0.62
		var wl := rng.randf_range(-1.0, 1.0)
		var wr := rng.randf_range(-1.0, 1.0)
		hp_l += (wl - hp_l) * hp_a
		lp_l += ((wl - hp_l) - lp_l) * lp_a
		hp_r += (wr - hp_r) * hp_a
		lp_r += ((wr - hp_r) - lp_r) * lp_a
		var tick_l := lp_l * exp(-t * 105.0) * 1.35
		var tick_r := lp_r * exp(-t * 105.0) * 1.35
		var edge := (sin(TAU * 1880.0 * t) * 0.42 + sin(TAU * 4120.0 * t) * 0.24) * exp(-t * 90.0)
		left[i] = tanh((thud + tick_l + edge) * 1.25) * att
		right[i] = tanh((thud + tick_r + edge * 0.92) * 1.25) * att
	return _make_normalised_stereo_wav(left, right, -2.0)


## Layer 2 Hit Feedback (Shield/Armor): instant crystalline carapace scrape +
## high-Q glass fracture chime (3.4 / 5.2 / 7.4 kHz).
static func _hit_shield_crack() -> AudioStreamWAV:
	var duration := 0.18
	var sample_count := int(duration * SAMPLE_RATE)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 202
	var hp_a := _alpha(2800.0)
	var hp_l := 0.0
	var hp_r := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var att := minf(t / 0.00025, 1.0)
		var wl := rng.randf_range(-1.0, 1.0)
		var wr := rng.randf_range(-1.0, 1.0)
		hp_l += (wl - hp_l) * hp_a
		hp_r += (wr - hp_r) * hp_a
		var grit_l := (wl - hp_l) * exp(-t * 70.0) * 0.72
		var grit_r := (wr - hp_r) * exp(-t * 70.0) * 0.72
		var chime_l := (sin(TAU * 3420.0 * t) * 0.46 + sin(TAU * 5180.0 * t) * 0.34 + sin(TAU * 7420.0 * t) * 0.22) * exp(-t * 28.0)
		var chime_r := (sin(TAU * 3435.0 * t) * 0.46 + sin(TAU * 5165.0 * t) * 0.34 + sin(TAU * 7440.0 * t) * 0.22) * exp(-t * 28.0)
		left[i] = tanh((grit_l + chime_l) * 1.25) * att
		right[i] = tanh((grit_r + chime_r) * 1.25) * att
	return _make_normalised_stereo_wav(left, right, -2.0)


## Layer 3 Hit Feedback (Headshot Dink): instant OW-inspired obsidian-glass
## bottle-cap "dink" (2.84 / 4.26 / 5.82 / 8.45 kHz) over a tight 185 Hz pop.
static func _hit_head_dink() -> AudioStreamWAV:
	var duration := 0.22
	var sample_count := int(duration * SAMPLE_RATE)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 203
	var hp_a := _alpha(3000.0)
	var hp_l := 0.0
	var hp_r := 0.0
	var pop_ph := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var att := minf(t / 0.0002, 1.0)
		pop_ph += TAU * lerpf(260.0, 110.0, 1.0 - exp(-t * 75.0)) / SAMPLE_RATE
		var pop := sin(pop_ph) * exp(-t * 55.0) * 0.56
		var wl := rng.randf_range(-1.0, 1.0)
		var wr := rng.randf_range(-1.0, 1.0)
		hp_l += (wl - hp_l) * hp_a
		hp_r += (wr - hp_r) * hp_a
		var crack_l := (wl - hp_l) * exp(-t * 140.0) * 0.85
		var crack_r := (wr - hp_r) * exp(-t * 140.0) * 0.85
		var dink_l := (sin(TAU * 2840.0 * t) * 0.58 + sin(TAU * 4260.0 * t) * 0.34 \
			+ sin(TAU * 5820.0 * t) * 0.26 + sin(TAU * 8450.0 * t) * 0.16) * exp(-t * 21.0)
		var dink_r := (sin(TAU * 2852.0 * t) * 0.58 + sin(TAU * 4248.0 * t) * 0.34 \
			+ sin(TAU * 5834.0 * t) * 0.26 + sin(TAU * 8430.0 * t) * 0.16) * exp(-t * 21.0)
		left[i] = tanh((pop + crack_l + dink_l) * 1.2) * att
		right[i] = tanh((pop + crack_r + dink_r) * 1.2) * att
	return _make_normalised_stereo_wav(left, right, -1.2)


## Layer 4 Hit Feedback (Kill Confirm): deep 80 Hz chest drop + radiant stereo
## crystal chime (up to 8.4 kHz air) that slices cleanly over gunfire.
static func _kill_confirm(head: bool) -> AudioStreamWAV:
	var duration := 0.36 if head else 0.28
	var sample_count := int(duration * SAMPLE_RATE)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(sample_count)
	right.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + (22 if head else 21)
	var punch_from := 230.0 if head else 195.0
	var punch_to := 68.0 if head else 56.0
	var f1 := 2140.0 if head else 1560.0
	var f2 := 3210.0 if head else 2340.0
	var f3 := 5480.0 if head else 4160.0
	var f4 := 8320.0 if head else 6240.0
	var phase := 0.0
	var hp_a := _alpha(2400.0)
	var hp_l := 0.0
	var hp_r := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var att := minf(t / 0.0003, 1.0)
		phase += TAU * lerpf(punch_from, punch_to, 1.0 - exp(-t * 22.0)) / SAMPLE_RATE
		var punch := sin(phase) * exp(-t * 12.5) * 0.92
		var wl := rng.randf_range(-1.0, 1.0)
		var wr := rng.randf_range(-1.0, 1.0)
		hp_l += (wl - hp_l) * hp_a
		hp_r += (wr - hp_r) * hp_a
		var snap_l := (wl - hp_l) * exp(-t * 85.0) * 0.58
		var snap_r := (wr - hp_r) * exp(-t * 85.0) * 0.58
		var decay_r := 11.5 if head else 15.0
		var ring_l := (sin(TAU * f1 * t) * 0.44 + sin(TAU * f2 * t) * 0.32 \
			+ sin(TAU * f3 * t) * 0.24 + sin(TAU * f4 * t) * 0.16) * exp(-t * decay_r)
		var ring_r := (sin(TAU * (f1 + 9.0) * t) * 0.44 + sin(TAU * (f2 - 11.0) * t) * 0.32 \
			+ sin(TAU * (f3 + 14.0) * t) * 0.24 + sin(TAU * (f4 - 18.0) * t) * 0.16) * exp(-t * decay_r)
		left[i] = tanh((punch + snap_l + ring_l) * 1.2) * att
		right[i] = tanh((punch + snap_r + ring_r) * 1.2) * att
	return _make_normalised_stereo_wav(left, right, -1.0 if head else -1.5)


## Player hurt: chest impact thud + sharp obsidian-crystal armor crackle so
## damage cuts cleanly through weapon fire and realm ambience.
static func _hurt_thump(duration: float, from: float, to: float, decay: float,
		grit: float, seed: int, heavy := false) -> AudioStreamWAV:
	var sample_count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + seed
	var grit_alpha := _legacy_alpha(0.16)
	var hp_alpha := _legacy_alpha(0.42)
	var phase := 0.0
	var sub_phase := 0.0
	var lowpass := 0.0
	var highpass_lp := 0.0
	var partials: Array[float] = [2380.0, 3620.0, 5140.0]
	if heavy:
		partials = [1960.0, 2940.0, 4380.0, 6120.0]
	var crack_decay := 34.0 if not heavy else 21.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var white := rng.randf_range(-1.0, 1.0)
		phase += TAU * lerpf(from, to, 1.0 - exp(-t * 32.0)) / SAMPLE_RATE
		sub_phase += TAU * lerpf(from * 0.55, to * 0.72, 1.0 - exp(-t * 18.0)) / SAMPLE_RATE
		var thud := sin(phase) * exp(-t * decay) * (0.95 if not heavy else 1.05)
		if heavy:
			thud += sin(sub_phase) * exp(-t * 11.0) * 0.55
		lowpass += (white - lowpass) * grit_alpha
		var dust := lowpass * exp(-t * 30.0) * grit * 1.45
		# High-frequency mineral/crystal fracture snap (cuts through gunshots).
		highpass_lp += (white - highpass_lp) * hp_alpha
		var crisp_noise := (white - highpass_lp) * (
			exp(-t * 78.0) * 0.52
			+ (exp(-maxf(t - 0.022, 0.0) * 65.0) * 0.34 if t >= 0.022 else 0.0)
		)
		var crystal := 0.0
		for p_idx in partials.size():
			var gain := (0.20 if not heavy else 0.24) / sqrt(float(p_idx + 1))
			crystal += sin(TAU * partials[p_idx] * t) * exp(-t * crack_decay) * gain
		var attack := minf(t / 0.002, 1.0)
		var release := minf((duration - t) / 0.015, 1.0)
		var mixed := tanh((thud + dust + crisp_noise + crystal) * 1.38) * attack * release
		var value := int(clampf(mixed, -1.0, 1.0) * 32767.0) & 0xFFFF
		data[i * 2] = value & 0xFF
		data[i * 2 + 1] = (value >> 8) & 0xFF
	return _make_wav(data)


## Restrained dual-tone obsidian crystal chime played once when crossing into low HP.
static func _low_hp_alert() -> AudioStreamWAV:
	var duration := 0.38
	var sample_count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var tone_a := (sin(TAU * 784.0 * t) * 0.44 + sin(TAU * 1568.0 * t) * 0.16) * exp(-t * 10.5)
		var tone_b := 0.0
		if t >= 0.11:
			var local := t - 0.11
			tone_b = (sin(TAU * 587.33 * local) * 0.50 + sin(TAU * 1174.66 * local) * 0.18) * exp(-local * 8.5)
		var attack := minf(t / 0.004, 1.0)
		var release := minf((duration - t) / 0.03, 1.0)
		var mixed := tanh((tone_a + tone_b) * 1.15) * attack * release * 0.85
		var value := int(clampf(mixed, -1.0, 1.0) * 32767.0) & 0xFFFF
		data[i * 2] = value & 0xFF
		data[i * 2 + 1] = (value >> 8) & 0xFF
	return _make_wav(data)


## Crisp crystalline phase-shift shimmer for elite blink telegraphs.
static func _elite_blink() -> AudioStreamWAV:
	var duration := 0.26
	var sample_count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240799
	var lp := 0.0
	var hp_alpha := _legacy_alpha(0.35)
	var phase := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var white := rng.randf_range(-1.0, 1.0)
		lp += (white - lp) * hp_alpha
		var freq := lerpf(540.0, 1880.0, clampf(t / 0.14, 0.0, 1.0))
		phase += TAU * freq / SAMPLE_RATE
		var sweep := sin(phase) * exp(-t * 12.0) * 0.42
		var shimmer := (sin(TAU * 2640.0 * t) * 0.20 + sin(TAU * 3960.0 * t) * 0.14) * exp(-t * 15.0)
		var whoosh := (white - lp) * sin(PI * clampf(t / duration, 0.0, 1.0)) * 0.34
		var attack := minf(t / 0.003, 1.0)
		var release := minf((duration - t) / 0.02, 1.0)
		var mixed := tanh((sweep + shimmer + whoosh) * 1.2) * attack * release * 0.88
		var value := int(clampf(mixed, -1.0, 1.0) * 32767.0) & 0xFFFF
		data[i * 2] = value & 0xFF
		data[i * 2 + 1] = (value >> 8) & 0xFF
	return _make_wav(data)


## Low-health heartbeat: two soft low thumps ("lub-dub"). One beat is short so
## the caller can replay it at a health-dependent rate instead of pitching it.
static func _heartbeat() -> AudioStreamWAV:
	var duration := 0.42
	var beats := [0.0, 0.16]
	var sample_count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var value := 0.0
		for b in beats.size():
			var local := t - float(beats[b])
			if local < 0.0:
				continue
			var freq := 56.0 if b == 0 else 46.0
			var amp := 0.9 if b == 0 else 0.65
			value += sin(TAU * freq * local) * exp(-local * 22.0) * amp * minf(local / 0.006, 1.0)
		var sample := int(clampf(tanh(value * 1.3), -1.0, 1.0) * 32767.0) & 0xFFFF
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	return _make_wav(data)


static func _click_sequence(times: Array[float], click_duration: float) -> AudioStreamWAV:
	var total := times[times.size() - 1] + click_duration + 0.03
	var sample_count := int(total * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var value := 0.0
		for click_time in times:
			var local_t := t - click_time
			if local_t >= 0.0 and local_t < click_duration:
				var envelope := exp(-local_t * 70.0)
				value += rng.randf_range(-1.0, 1.0) * envelope * 0.7
		value = clampf(value, -1.0, 1.0)
		var sample := int(value * 32767.0) & 0xFFFF
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	return _make_wav(data)


## Knife swing built from two noise layers:
##  - a low "air whoosh" with a fast attack,
##  - a bright, short "blade shimmer" (high-frequency filtered noise).
## Heavy swings are longer, deeper and slower.
static func _knife_swing(duration: float, amp: float, shimmer_amount: float, lowpass_factor: float) -> AudioStreamWAV:
	var sample_count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + int(duration * 1000.0)
	var lp_alpha := _legacy_alpha(lowpass_factor)
	var lowpass := 0.0
	var attack := 0.05

	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var env := t / attack if t < attack else exp(-(t - attack) * 10.0)

		var white := rng.randf_range(-1.0, 1.0)
		lowpass += (white - lowpass) * lp_alpha
		var whoosh := lowpass * env * amp

		# High-frequency shimmer: subtract the lowpass from the raw noise and
		# fade it quickly for a metallic edge.
		var shimmer := (white - lowpass) * env * shimmer_amount * exp(-t * 16.0)

		var value := int(clampf(whoosh + shimmer, -1.0, 1.0) * 32767.0) & 0xFFFF
		data[i * 2] = value & 0xFF
		data[i * 2 + 1] = (value >> 8) & 0xFF
	return _make_wav(data)


## Knife impact: a low body punch falling 135 -> 50 Hz, a filtered crunch and a
## few short crystal slice partials. The punch carries the weight, the partials
## give the obsidian edge that a plain noise burst never had.
static func _knife_hit(duration: float, amp: float) -> AudioStreamWAV:
	var sample_count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 99
	var crunch_alpha := _legacy_alpha(0.18)
	var partials := [3320.0, 4710.0, 6380.0]
	var phase := 0.0
	var lowpass := 0.0

	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var white := rng.randf_range(-1.0, 1.0)

		phase += TAU * lerpf(135.0, 50.0, 1.0 - exp(-t * 34.0)) / SAMPLE_RATE
		var punch := sin(phase) * exp(-t * 22.0) * amp

		lowpass += (white - lowpass) * crunch_alpha
		var crunch := lowpass * exp(-t * 38.0) * amp * 0.9

		var slice := 0.0
		for k in partials.size():
			slice += sin(TAU * float(partials[k]) * t) * exp(-t * (46.0 + 26.0 * k))
		slice *= minf(t / 0.0008, 1.0) * amp * 0.4 / partials.size()

		samples[i] = tanh((punch + crunch + slice) * 1.3) * minf(t / 0.002, 1.0)
	return _make_normalised_wav(samples, 0.0)


## Shield block: a dull hard-crystal thud under a short inharmonic metal ring,
## so a parried bullet never sounds like a landed hit.
static func _shield_block() -> AudioStreamWAV:
	var duration := 0.30
	var sample_count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 53
	var partials := [1390.0, 1930.0, 2870.0, 4520.0]
	var body_alpha := _legacy_alpha(0.24)
	var crack_alpha := _legacy_alpha(0.45)
	var phase := 0.0
	var body_lp := 0.0
	var crack_lp := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var white := rng.randf_range(-1.0, 1.0)
		phase += TAU * lerpf(118.0, 52.0, 1.0 - exp(-t * 30.0)) / SAMPLE_RATE
		var thud := sin(phase) * exp(-t * 20.0) * 0.85
		body_lp += (white - body_lp) * body_alpha
		var body := body_lp * exp(-t * 42.0) * 0.8
		crack_lp += (white - crack_lp) * crack_alpha
		var crack := (white - crack_lp) * minf(t / 0.0012, 1.0) * exp(-t * 110.0) * 0.5
		var ring := 0.0
		for k in partials.size():
			ring += sin(TAU * float(partials[k]) * t) * exp(-t * (11.0 + 3.0 * k))
		ring *= minf(t / 0.002, 1.0) * 0.16
		samples[i] = tanh((thud + body + crack + ring) * 1.4) * minf(t / 0.002, 1.0)
	return _make_normalised_wav(samples, PEAK_TARGET_DB)


## Low-ammo cue: a tiny high crystal tick meant to layer over the last shots.
## Low-ammo cue: metallic hollow-chamber crystal ping layered with a real CC0
## bolt click; weapon.gd pitches it progressively higher over the last 25% of
## every magazine.
static func _low_ammo_cue() -> AudioStreamWAV:
	var duration := 0.065
	var sample_count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 57
	var mech := _load_transient_pcm("mech_bolt")
	var tick_alpha := _legacy_alpha(0.5)
	var click_lp := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var white := rng.randf_range(-1.0, 1.0)
		click_lp += (white - click_lp) * tick_alpha
		var tick := (white - click_lp) * exp(-t * 300.0) * 0.45
		var bolt := mech[i] * 0.55 if i < mech.size() else 0.0
		var chime := (sin(TAU * 3920.0 * t) * 0.52 + sin(TAU * 6320.0 * t) * 0.38 \
			+ sin(TAU * 8420.0 * t) * 0.18) * exp(-t * 78.0) * minf(t / 0.0003, 1.0)
		samples[i] = tanh((tick + bolt + chime) * 1.15) * minf(t / 0.0004, 1.0)
	return _make_normalised_wav(samples, -5.0)


## Struck-metal ring: a few decaying sine partials over a short noise click.
## Clearly tonal, so a perfect blade strike never sounds like the dull thud of
## an ordinary one.
static func _ping(duration: float, partials: Array[float], decay: float) -> AudioStreamWAV:
	var sample_count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 7
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var value := rng.randf_range(-1.0, 1.0) * exp(-t * 120.0) * 0.5
		for k in partials.size():
			value += sin(TAU * partials[k] * t) * exp(-t * decay * (1.0 + 0.4 * k)) * 0.8 / partials.size()
		var sample := int(clampf(value, -1.0, 1.0) * 32767.0) & 0xFFFF
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	return _make_wav(data)


## Blade on stone: a low thud, a short crack and a noise body. A perfect strike
## adds a bright bell on top so it reads even over the building's flash.
static func _clock_thud(bell: bool) -> AudioStreamWAV:
	var duration := 0.5 if bell else 0.22
	var sample_count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + (41 if bell else 40)
	var body_alpha := _legacy_alpha(0.12)
	var crack_alpha := _legacy_alpha(0.5)
	var phase := 0.0
	var body_lp := 0.0
	var crack_lp := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var white := rng.randf_range(-1.0, 1.0)
		phase += TAU * lerpf(140.0, 52.0, 1.0 - exp(-t * 20.0)) / SAMPLE_RATE
		var thud := sin(phase) * exp(-t * 18.0) * 0.95
		body_lp += (white - body_lp) * body_alpha
		var body := body_lp * exp(-t * 26.0)
		crack_lp += (white - crack_lp) * crack_alpha
		var crack := (white - crack_lp) * minf(t / 0.002, 1.0) * exp(-t * 60.0) * 0.5
		var mixed := thud + body + crack
		if bell:
			for partial in [1320.0, 1760.0, 2640.0]:
				mixed += sin(TAU * partial * t) * exp(-t * 6.0) * 0.14
		samples[i] = tanh(mixed * 1.3) * minf(t / 0.002, 1.0)
	return _make_normalised_wav(samples, PEAK_TARGET_DB)


## The stopped clock breaking open: a heavy crunch, then a clock spring letting
## go (a fast falling tone) with a small metallic chime over it.
static func _clock_break() -> AudioStreamWAV:
	var duration := 0.95
	var sample_count := int(duration * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(sample_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240712 + 44
	var crunch_alpha := _legacy_alpha(0.28)
	var hiss_alpha := _legacy_alpha(0.7)
	var phase := 0.0
	var crunch_lp := 0.0
	var hiss_lp := 0.0
	for i in sample_count:
		var t := float(i) / SAMPLE_RATE
		var white := rng.randf_range(-1.0, 1.0)
		phase += TAU * lerpf(130.0, 38.0, 1.0 - exp(-t * 14.0)) / SAMPLE_RATE
		var thud := sin(phase) * exp(-t * 8.0)
		crunch_lp += (white - crunch_lp) * crunch_alpha
		var crunch := crunch_lp * exp(-t * 7.0) * 1.2
		hiss_lp += (white - hiss_lp) * hiss_alpha
		var hiss := (white - hiss_lp) * minf(t / 0.004, 1.0) * exp(-t * 26.0) * 0.45
		var spring := sin(TAU * lerpf(1500.0, 480.0, minf(t / 0.5, 1.0)) * t) \
			* exp(-t * 3.2) * (0.16 + 0.05 * sin(t * 90.0)) * minf(t / 0.01, 1.0)
		var chime := sin(TAU * 1980.0 * t) * exp(-t * 4.5) * 0.1
		samples[i] = tanh((thud + crunch + hiss + spring + chime) * 1.2) * minf(t / 0.002, 1.0)
	return _make_normalised_wav(samples, PEAK_TARGET_DB)


## Float samples scaled so the loudest one sits at `target_db`, then written as
## 16-bit PCM. Used to keep the three guns at the same level.
static func _make_normalised_wav(samples: PackedFloat32Array, target_db: float) -> AudioStreamWAV:
	var peak := 0.0
	for value in samples:
		peak = maxf(peak, absf(value))
	var gain := pow(10.0, target_db / 20.0) / maxf(peak, 0.0001)
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var value := int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0) & 0xFFFF
		data[i * 2] = value & 0xFF
		data[i * 2 + 1] = (value >> 8) & 0xFF
	return _make_wav(data)


static func _make_normalised_stereo_wav(left: PackedFloat32Array, right: PackedFloat32Array, target_db: float) -> AudioStreamWAV:
	var count := mini(left.size(), right.size())
	var peak := 0.0
	for i in count:
		peak = maxf(peak, maxf(absf(left[i]), absf(right[i])))
	var gain := pow(10.0, target_db / 20.0) / maxf(peak, 0.0001)
	var data := PackedByteArray()
	data.resize(count * 4)
	for i in count:
		var lv := int(clampf(left[i] * gain, -1.0, 1.0) * 32767.0) & 0xFFFF
		var rv := int(clampf(right[i] * gain, -1.0, 1.0) * 32767.0) & 0xFFFF
		var off := i * 4
		data[off] = lv & 0xFF
		data[off + 1] = (lv >> 8) & 0xFF
		data[off + 2] = rv & 0xFF
		data[off + 3] = (rv >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = true
	stream.data = data
	return stream


static func _make_wav(data: PackedByteArray) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream
