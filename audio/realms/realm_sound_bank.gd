class_name RealmSoundBank
extends RefCounted
## Original mathematical synthesis, cached PCM. No external samples or global RNG.
const RATE := 22050
const KINDS := [
	&"warm_pad", &"pendulum", &"heartbeat", &"gears", &"second_tick", &"delayed_burst",
	&"room_clear_impact", &"boss_clear_impact", &"orb_crystallize", &"gate_crystal_unlock",
]
static var _cache: Dictionary = {}

static func get_sound(kind: StringName, loop := false) -> AudioStreamWAV:
	assert(KINDS.has(kind), "Unknown realm audio cue")
	var key := String(kind) + ("_loop" if loop else "")
	if _cache.has(key): return _cache[key]
	var duration := 4.0 if loop else _duration_for(kind)
	var data := PackedByteArray()
	var count := int(RATE * duration)
	data.resize(count * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 17600 + String(kind).hash()
	var low := 0.0
	for i in count:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.025)
		var value := sample(kind, t, noise, low)
		var envelope := 1.0 if loop else _envelope_for(kind, t, duration)
		# Seam window avoids a discontinuity when ambient loops wrap.
		if loop: envelope *= minf(t / 0.03, 1.0) * minf((duration-t)/0.03, 1.0)
		for channel in 2:
			data.encode_s16(i*4+channel*2, int(clampf(tanh(value)*envelope*0.5,-0.95,0.95)*32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = true
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = count
	_cache[key] = stream
	return stream

static func _duration_for(kind: StringName) -> float:
	match kind:
		&"room_clear_impact": return 1.65
		&"boss_clear_impact": return 2.35
		&"orb_crystallize": return 1.35
		&"gate_crystal_unlock": return 0.95
		_: return 0.8

static func _envelope_for(kind: StringName, t: float, duration: float) -> float:
	match kind:
		&"room_clear_impact":
			return minf(t / 0.004, 1.0) * minf((duration - t) / 0.10, 1.0)
		&"boss_clear_impact":
			return minf(t / 0.004, 1.0) * minf((duration - t) / 0.14, 1.0)
		&"orb_crystallize":
			return minf(t / 0.02, 1.0) * minf((duration - t) / 0.10, 1.0)
		&"gate_crystal_unlock":
			return minf(t / 0.01, 1.0) * minf((duration - t) / 0.08, 1.0)
		_:
			return minf(t / 0.008, 1.0) * exp(-t * 5.0)

static func sample(kind: StringName, t: float, noise: float, low: float) -> float:
	match kind:
		&"warm_pad": return sin(TAU*55*t)*0.25 + sin(TAU*82.5*t)*0.12 + low*0.5
		&"pendulum": return sin(TAU*440*t)*exp(-t*25)*0.7 + low*exp(-t*12)
		&"heartbeat": return sin(TAU*52*t)*exp(-fmod(t,0.16)*26)*0.7
		&"gears": return sin(TAU*130*t)*0.08 + noise*0.06 + sin(TAU*780*t)*0.06
		&"second_tick": return noise*exp(-t*65) + sin(TAU*2300*t)*exp(-t*55)*0.5
		&"delayed_burst": return sin(TAU*(65*t+25*(1-exp(-t*12))))*exp(-t*6)+low*4
		&"room_clear_impact":
			# Deep obsidian vacuum sub-drop + crisp quartz strike + unseal shimmer swell aligned to ~0.63..1.05s release.
			var sub := sin(TAU * (34.0 * t + 16.0 * (1.0 - exp(-t * 14.0)))) * exp(-t * 2.4) * 1.35
			var crack := (noise * 0.48 + low * 1.85) * exp(-t * 36.0)
			var chime := (
				sin(TAU * 440.0 * t) * 0.34 * exp(-t * 1.9)
				+ sin(TAU * 659.25 * t) * 0.28 * exp(-t * 2.2)
				+ sin(TAU * 1318.5 * t) * 0.18 * exp(-t * 3.4)
				+ sin(TAU * 2217.4 * t) * 0.11 * exp(-t * 6.0)
			)
			var rel_env := smoothstep(0.58, 0.74, t) * (1.0 - smoothstep(0.92, 1.45, t))
			var release_swell := (
				sin(TAU * 880.0 * t) * 0.20
				+ sin(TAU * 1318.5 * t) * 0.14
				+ sin(TAU * 1760.0 * t) * 0.08
				+ low * 0.40
			) * rel_env
			return sub + crack + chime + release_swell
		&"boss_clear_impact":
			# Monolith sub-bass drop (24..38 Hz) + quartz shatter transient + obsidian chord + unseal bloom (1.08..1.85s).
			var monolith_sub := sin(TAU * (26.0 * t + 15.0 * (1.0 - exp(-t * 11.0)))) * exp(-t * 1.6) * 1.48
			var sub_overtone := sin(TAU * 52.0 * t) * exp(-t * 2.2) * 0.46
			var shatter := (noise * 0.62 + low * 2.20) * exp(-t * 30.0)
			var chord := (
				sin(TAU * 220.0 * t) * 0.34 * exp(-t * 1.45)
				+ sin(TAU * 329.63 * t) * 0.28 * exp(-t * 1.65)
				+ sin(TAU * 440.0 * t) * 0.26 * exp(-t * 1.85)
				+ sin(TAU * 659.25 * t) * 0.20 * exp(-t * 2.2)
				+ sin(TAU * 1318.5 * t) * 0.14 * exp(-t * 3.0)
			)
			var boss_rel_env := smoothstep(1.06, 1.32, t) * (1.0 - smoothstep(1.58, 2.20, t))
			var boss_release_swell := (
				sin(TAU * 440.0 * t) * 0.20
				+ sin(TAU * 659.25 * t) * 0.16
				+ sin(TAU * 1318.5 * t) * 0.12
				+ low * 0.50
			) * boss_rel_env
			return monolith_sub + sub_overtone + shatter + chord + boss_release_swell
		&"orb_crystallize":
			# Ascending crystalline lock-in resonance as obsidian facets converge.
			var rise := sin(TAU * (260.0 * t + 75.0 * t * t)) * exp(-t * 2.6) * 0.32
			var shimmer := (
				sin(TAU * 523.25 * t) * 0.24 * exp(-t * 2.4)
				+ sin(TAU * 783.99 * t) * 0.22 * exp(-maxf(t - 0.18, 0.0) * 2.9) * smoothstep(0.14, 0.24, t)
				+ sin(TAU * 1567.98 * t) * 0.14 * exp(-maxf(t - 0.32, 0.0) * 4.2) * smoothstep(0.28, 0.36, t)
			)
			var snap_t := maxf(t - 0.62, 0.0)
			var snap := (sin(TAU * 1174.66 * snap_t) * 0.30 + noise * 0.14) * exp(-snap_t * 22.0) * smoothstep(0.60, 0.625, t)
			return rise + shimmer + snap
		&"gate_crystal_unlock":
			var tone := (
				sin(TAU * 329.63 * t) * 0.32 * exp(-t * 3.0)
				+ sin(TAU * 493.88 * t) * 0.26 * exp(-t * 3.4)
				+ sin(TAU * 987.77 * t) * 0.15 * exp(-t * 5.2)
			)
			var grind := low * 0.55 * exp(-t * 9.0)
			return tone + grind
	return low
