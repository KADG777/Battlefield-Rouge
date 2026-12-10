shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float water_clock = 0.0;
uniform vec4 deep_color : source_color = vec4(0.025, 0.055, 0.085, 1.0);
uniform vec4 spray_color : source_color = vec4(0.46, 0.58, 0.66, 1.0);
uniform vec4 mist_emission : source_color = vec4(0.09, 0.15, 0.20, 1.0);

float stream_hash(vec2 p) {
	vec3 h = fract(p.xyx * 0.1031);
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float stream_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(stream_hash(i), stream_hash(i + vec2(1.0, 0.0)), f.x),
		mix(stream_hash(i + vec2(0.0, 1.0)), stream_hash(i + 1.0), f.x), f.y);
}

void vertex() {
	float phase = UV.y * 24.0 - water_clock * 3.2;
	float folds = sin(UV.x * 31.0 + phase * 0.61) + 0.38 * sin(UV.x * 55.0 - phase);
	VERTEX.z += folds * 0.058 * sin(UV.y * 2.6);
}

void fragment() {
	float time = water_clock;
	float run = UV.y * 18.0 - time * 3.8;
	float meander = stream_noise(vec2(UV.x * 11.0, run * 0.29)) * 0.85;
	float threads = stream_noise(vec2(UV.x * 92.0 + meander, run));
	float fine = stream_noise(vec2(UV.x * 160.0 - meander * 0.7, run * 1.45));
	float broad = stream_noise(vec2(UV.x * 22.0 + meander * 0.51, run * 0.45));

	float crest = smoothstep(0.46, 0.86, threads * 0.38 + broad * 0.44 + fine * 0.18);
	float aeration = smoothstep(0.68, 1.0, UV.y + threads * 0.16);
	float lip = (1.0 - smoothstep(0.0, 0.14, UV.y)) * smoothstep(0.32, 0.82, threads);
	float edge_fade = smoothstep(0.0, 0.07, UV.x) * smoothstep(0.0, 0.07, 1.0 - UV.x);
	float foam = clamp((crest * 0.62 + aeration * 0.38 + lip * 0.55) * (0.4 + 0.6 * edge_fade), 0.0, 1.0);

	// Darker shadowed water core with silky silver-spray threads (avoids flat matte curtain look)
	ALBEDO = mix(deep_color.rgb, spray_color.rgb, 0.10 + foam * 0.78);
	EMISSION = mist_emission.rgb * (0.10 + foam * 0.58);
	ROUGHNESS = mix(0.08, 0.44, foam);
	SPECULAR = mix(0.86, 0.35, foam);
	CLEARCOAT = (1.0 - foam) * 0.65;
	CLEARCOAT_ROUGHNESS = 0.06;
}
