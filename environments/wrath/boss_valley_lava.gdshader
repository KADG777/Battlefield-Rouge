shader_type spatial;
render_mode diffuse_burley;

uniform float flow_time = 0.0;
uniform float heat : hint_range(0.0, 1.0) = 1.0;
uniform bool cliff_flow = false;
varying vec2 pool_position;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise_at(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	pool_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	if (cliff_flow) {
		// UV.y increases downhill. The bright threads move toward the lake.
		float down = UV.y - flow_time * 2.3;
		float ripples = noise_at(vec2(UV.x * 8.7, down * 0.35));
		float threads = sin(UV.x * 47.0 + 4.0 * ripples);
		float edge = smoothstep(0.015, 0.17, min(UV.x, 1.0 - UV.x));
		float molten = edge * (0.45 + 0.55 * ripples) * heat;
		float core = edge * smoothstep(0.21, 0.95, threads * 0.39 + ripples * 0.70) * heat;
		ALBEDO = mix(vec3(0.030, 0.018, 0.023), vec3(0.47, 0.071, 0.009), molten);
		EMISSION = vec3(1.7, 0.16, 0.009) * molten + vec3(2.7, 0.92, 0.082) * core;
		ROUGHNESS = mix(0.89, 0.49, molten);
	} else {
		// Drifting crust on one liquid level. Heat changes the surface, not its height.
		vec2 p = pool_position * 0.38 + vec2(0.016, 0.039) * flow_time;
		float shear = noise_at(p * 0.67);
		vec2 folded = p + vec2(shear, noise_at(p * 0.72 + 13.2)) * 1.8;
		float plate = noise_at(folded) * 0.76 + noise_at(folded * 2.75) * 0.24;
		float grain = noise_at(folded * 8.4);
		float channel = abs(plate - 0.53);
		float molten = (1.0 - smoothstep(0.027, 0.19, channel)) * heat;
		float core = (1.0 - smoothstep(0.012, 0.066, channel)) * heat;
		vec3 crust = mix(vec3(0.026, 0.016, 0.023), vec3(0.14, 0.041, 0.024), grain);
		ALBEDO = mix(crust, vec3(0.53, 0.086, 0.014), molten);
		EMISSION = vec3(1.32, 0.16, 0.015) * molten + vec3(1.30, 0.54, 0.060) * core;
		ROUGHNESS = mix(0.84, 0.43, molten);
	}
}
