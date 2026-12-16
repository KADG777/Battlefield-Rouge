class_name SorrowSoundBank
extends RefCounted
## Original deterministic PCM. Local noise generator never advances gameplay RNG.
const KINDS := [
	&"rain", &"water_bell", &"tear_return", &"tear_spray", &"tear_burst",
	&"glass", &"water_step", &"water_slide", &"corroder_dive", &"corroder_emerge",
]
const RATE := 22050
const RAIN_SECONDS := 4.0
const RAIN_OVERLAP := 0.25
const MOTION_GAIN := 0.38
const MOTION_VOLUME_DB := -17.0
const MOTION_FADE_IN := 0.075
const MOTION_FADE_OUT := 0.18
static var _cache: Dictionary = {}

static func get_sound(kind: StringName, loop := false) -> AudioStreamWAV:
	var key := String(kind) + ("_loop" if loop else "")
	if _cache.has(key): return _cache[key]
	if kind == &"water_step" or kind == &"water_slide":
		_cache[key] = _motion_water(kind == &"water_slide",loop)
		return _cache[key]
	if kind == &"rain":
		_cache[key] = _rain_bed(loop)
		return _cache[key]
	var duration := 0.6
	match kind:
		&"water_bell": duration = 2.4
		&"tear_return": duration = 1.1
		&"tear_spray": duration = 0.65
		&"tear_burst": duration = 0.52
		&"water_slide": duration = 0.65
		&"glass": duration = 0.42
		&"corroder_dive": duration = 0.50
		&"corroder_emerge": duration = 0.72
	var rng := RandomNumberGenerator.new()
	rng.seed = 179
	var data := PackedByteArray()
	var count := int(RATE * duration)
	data.resize(count * 2)
	var low := 0.0
	for i in count:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low += (noise - low) * 0.16
		var value := 0.0
		match kind:
			&"water_bell":
				for harmonic in [1.0, 2.76, 4.07, 5.43]:
					value += sin(TAU * 196.0 * harmonic * t + 0.015 * sin(t * 19.0)) * exp(-t * (1.8 + harmonic)) * 0.3 / sqrt(harmonic)
			&"tear_return":
				value = low * sin(PI * t / duration) * 0.3
				for frequency in [392.0, 587.33, 783.99]:
					value += sin(TAU * (frequency * t - 40.0 * t * t)) * sin(PI * t / duration) * exp(-t * 2.0) * 0.18
			&"tear_spray":
				# Three water jets follow the actual three-projectile tear volley.
				for onset in [0.0, 0.035, 0.07]:
					var age: float = t - float(onset)
					if age >= 0:
						value += (noise - low) * exp(-age * 16.0) * 0.24 + sin(TAU * (950.0 * age - 580.0 * age * age)) * exp(-age * 23.0) * 0.12
			&"tear_burst":
				# Crisp crystalline chime + tight hydro snap for 3-tear empowered burst.
				value += low * exp(-t * 11.0) * 0.28 + (noise - low) * exp(-t * 26.0) * 0.24
				value += sin(TAU * (220.0 * t - 95.0 * t * t)) * exp(-t * 14.0) * 0.22
				for freq in [1760.0, 2637.0, 3520.0, 5274.0]:
					value += sin(TAU * float(freq) * t) * exp(-t * 13.5) * 0.095
				if t >= 0.045:
					var echo_t := t - 0.045
					value += (noise - low) * exp(-echo_t * 22.0) * 0.14 + sin(TAU * 3136.0 * echo_t) * exp(-echo_t * 16.0) * 0.08
			&"glass":
				for frequency in [2700.0, 4250.0, 6150.0, 8310.0]:
					value += sin(TAU * frequency * t) * exp(-t * 18.0) * 0.15
				for onset in [0.0, 0.037, 0.083, 0.146]:
					if t >= onset: value += (noise - low) * exp(-(t-onset)*75.0) * 0.19
			&"corroder_dive":
				# Muffled underwater suction + downward dark-water pressure plunge.
				var plunge_freq := lerpf(165.0, 52.0, clampf(t / duration, 0.0, 1.0))
				var plunge := sin(TAU * plunge_freq * t) * exp(-t * 6.5) * 0.42
				var swirl := low * sin(PI * clampf(t / duration, 0.0, 1.0)) * 0.45
				var bubbles := sin(TAU * (340.0 + 180.0 * sin(t * 28.0)) * t) * exp(-t * 9.0) * 0.16
				value = plunge + swirl + bubbles
			&"corroder_emerge":
				# Surging water swell + penetrating ice-crystal breach hiss for behind-back readability.
				var swell_env := sin(PI * clampf(t / duration, 0.0, 1.0))
				var surge_freq := lerpf(92.0, 215.0, clampf(t / 0.28, 0.0, 1.0))
				var surge := sin(TAU * surge_freq * t) * exp(-t * 4.8) * 0.46
				var spray := (noise - low) * (exp(-t * 6.5) * 0.42 + swell_env * 0.16)
				var ice_hiss := 0.0
				for freq in [1860.0, 2790.0, 3940.0, 5280.0]:
					ice_hiss += sin(TAU * freq * t + 0.08 * sin(t * 42.0)) * exp(-t * 8.2) * 0.13
				var snap := (noise - low) * exp(-maxf(t - 0.04, 0.0) * 48.0) * 0.34 if t >= 0.04 else 0.0
				value = tanh((surge + spray + ice_hiss + snap) * 1.15) * 0.92
		var attack := minf(t / 0.003, 1.0)
		var release := minf((duration-t) / 0.025, 1.0)
		if loop: attack = 1.0; release = 1.0
		data.encode_s16(i*2, int(clampf(value*attack*release, -0.9, 0.9)*32767))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	if loop:
		sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		sound.loop_end = count
	_cache[key] = sound
	return sound

static func _motion_water(sliding: bool, loop: bool) -> AudioStreamWAV:
	# Original filtered-noise water: diffuse flow with moving liquid resonances.
	# No recording data, pitched bass strike, or abrupt percussive attack.
	var duration := 0.65 if sliding else 0.6
	var count := int(RATE*duration)
	var rng := RandomNumberGenerator.new()
	rng.seed = 17971 if sliding else 17970
	var phase := rng.randf_range(0,TAU)
	var fast := 0.0
	var low := 0.0
	var noise_old := 0.0
	var noise_older := 0.0
	var liquid_old := 0.0
	var liquid_older := 0.0
	var softened := 0.0
	var data := PackedByteArray()
	data.resize(count*2)
	for index in count:
		var t := float(index)/RATE
		var noise := rng.randf_range(-1,1)
		fast += (noise-fast)*0.22
		low += (noise-low)*0.03
		var frequency := 1050.0+300.0*sin(t*8.0+phase)+110.0*sin(t*19.0)
		var angle := TAU*frequency/RATE
		var alpha := sin(angle)/(2.0*0.85)
		var divisor := 1.0+alpha
		var liquid := (alpha*(noise-noise_older)+2.0*cos(angle)*liquid_old-(1.0-alpha)*liquid_older)/divisor
		noise_older = noise_old
		noise_old = noise
		liquid_older = liquid_old
		liquid_old = liquid
		var texture := 0.68+0.20*sin(t*11.0+phase)+0.12*sin(t*23.0+phase*0.7)
		var envelope := smoothstep(0,MOTION_FADE_IN,t)*smoothstep(0,MOTION_FADE_OUT,duration-t)
		# Round off the bright hiss as well as reducing level.
		var flow := liquid*0.24+(fast-low)*0.09+low*0.18
		softened += (flow-softened)*0.30
		var value := softened*texture*envelope*MOTION_GAIN
		data.encode_s16(index*2,int(clampf(value,-0.9,0.9)*32767))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	if loop:
		sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		sound.loop_end = count
	return sound

static func _rain_bed(loop: bool) -> AudioStreamWAV:
	# Continuous diffuse rain, without the old 13 regularly struck resonances.
	# Generate an extra tail and overlap it into the head to make the wrap soft.
	var count := int(RATE*RAIN_SECONDS)
	var overlap := int(RATE*RAIN_OVERLAP)
	var samples := PackedFloat32Array()
	samples.resize(count+overlap)
	var rng := RandomNumberGenerator.new()
	rng.seed = 179
	var soft := 0.0
	var low := 0.0
	for index in samples.size():
		var noise := rng.randf_range(-1,1)
		soft += (noise-soft)*0.18
		low += (noise-low)*0.035
		var phase := TAU*float(index)/count
		var swell := 0.85+0.10*sin(phase)+0.05*cos(phase*2)
		samples[index] = (soft*0.19+low*0.24)*swell*0.85
	var data := PackedByteArray()
	data.resize(count*2)
	for index in count:
		var value := samples[index]
		if loop and index < overlap:
			value = lerpf(samples[count+index],value,smoothstep(0,1,float(index)/overlap))
		elif not loop:
			value *= minf(float(index)/(RATE*0.12),1)*minf(float(count-index)/(RATE*0.20),1)
		data.encode_s16(index*2,int(clampf(value,-0.9,0.9)*32767))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	if loop:
		sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		sound.loop_end = count
	return sound
