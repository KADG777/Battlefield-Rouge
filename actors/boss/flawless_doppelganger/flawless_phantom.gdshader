shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Anti-plastic Mind-Phantom spectral afterimage shader:
// Obsidian translucent crystal shell with gold-violet Fresnel rim glow,
// subtle diagonal fracture/scanline shimmer, and crystal dissolve transition.
uniform vec4 obsidian_color : source_color = vec4(0.055, 0.045, 0.095, 1.0);
uniform vec4 rim_gold : source_color = vec4(0.98, 0.82, 0.44, 1.0);
uniform vec4 rim_violet : source_color = vec4(0.68, 0.36, 1.0, 1.0);
uniform float windup_glow : hint_range(0.0, 2.5) = 0.0;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.1, 1.0) = 0.80;

varying vec3 local_pos;
varying vec3 world_pos;

float _fracture_hash(vec3 p) {
	vec3 q = fract(p * vec3(0.3183099, 0.3678794, 0.4192837) + vec3(0.11, 0.17, 0.23));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

float _crystal_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = _fracture_hash(i + vec3(0.0, 0.0, 0.0));
	float n100 = _fracture_hash(i + vec3(1.0, 0.0, 0.0));
	float n010 = _fracture_hash(i + vec3(0.0, 1.0, 0.0));
	float n110 = _fracture_hash(i + vec3(1.0, 1.0, 0.0));
	float n001 = _fracture_hash(i + vec3(0.0, 0.0, 1.0));
	float n101 = _fracture_hash(i + vec3(1.0, 0.0, 1.0));
	float n011 = _fracture_hash(i + vec3(0.0, 1.0, 1.0));
	float n111 = _fracture_hash(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

void vertex() {
	local_pos = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = clamp(dissolve, 0.0, 1.0);
	float mask_noise = _crystal_noise(local_pos * 4.8 + vec3(0.0, 1.3, 0.7));
	float dissolve_edge = 0.0;
	if (d > 0.001) {
		if (mask_noise < d) {
			discard;
		}
		dissolve_edge = 1.0 - smoothstep(d, d + 0.14, mask_noise);
	}

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.6);

	// Diagonal fracture veins + subtle spectral scanline shimmer
	float diag_a = abs(sin(local_pos.y * 14.5 + local_pos.x * 10.5 - local_pos.z * 8.0));
	float diag_b = abs(cos(local_pos.y * 9.0 - local_pos.x * 13.0 + local_pos.z * 11.5));
	float fracture = 1.0 - smoothstep(0.0, 0.085, min(diag_a, diag_b));
	float scan = 0.5 + 0.5 * sin(world_pos.y * 26.0 + world_pos.x * 9.0 - TIME * 5.2);
	float shimmer = pow(scan, 4.0) * 0.45;

	float gold_mix = clamp(0.35 + 0.45 * sin(TIME * 2.4 + local_pos.y * 3.5) + windup_glow * 0.35, 0.0, 1.0);
	vec3 rim_color = mix(rim_violet.rgb, rim_gold.rgb, gold_mix);

	ALBEDO = mix(obsidian_color.rgb, rim_violet.rgb * 0.22, fresnel * 0.45);
	METALLIC = 0.64;
	ROUGHNESS = 0.16;
	SPECULAR = 0.9;

	float rim_power = fresnel * (1.55 + windup_glow * 1.45);
	float vein_power = fracture * (0.95 + windup_glow * 0.9);
	float edge_power = dissolve_edge * 4.2;
	vec3 em = rim_color * (rim_power + shimmer * (0.38 + windup_glow * 0.45))
		+ rim_gold.rgb * (vein_power + edge_power)
		+ rim_violet.rgb * (windup_glow * 0.35);
	EMISSION = em;

	float alpha_shell = clamp(opacity * (0.62 + fresnel * 0.38 + fracture * 0.14 + dissolve_edge * 0.35), 0.25, 0.96);
	ALPHA = alpha_shell;
}
