shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Production Ultra-1 Obsidian Astrolabe Rift Veil Shader
// Deep carved obsidian octagonal void with receding multi-layer parallax prism rings,
// crisp Fresnel refraction hairlines, selected-state resonance boost, and solemn
// matte basalt collapse when locked.

uniform vec4 accent_color : source_color = vec4(0.76, 0.56, 0.96, 1.0);
uniform vec4 rim_color : source_color = vec4(0.94, 0.95, 1.0, 1.0);
uniform vec4 void_color : source_color = vec4(0.005, 0.007, 0.013, 1.0);
uniform float locked_amount : hint_range(0.0, 1.0) = 0.0;
uniform float selected_boost : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;

const float TAU_ = 6.28318530718;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.07 + vec2(1.7, 9.2);
		a *= 0.48;
	}
	return v;
}

float sharp_line(float d, float w) {
	float fw = max(fwidth(d) * 1.35, 0.0022);
	return 1.0 - smoothstep(w - fw, w + fw, abs(d));
}

float oct_radius(vec2 p) {
	float r = length(p);
	float a = atan(p.y, p.x + 1e-5);
	float w = TAU_ / 8.0;
	float la = mod(a + w * 0.5, w) - w * 0.5;
	return r * cos(la) / cos(w * 0.5);
}

void fragment() {
	float t = TIME * (0.48 + selected_boost * 0.42) + time_offset;
	vec2 uv_c = UV * 2.0 - 1.0;

	vec3 view_dir = normalize(VIEW);
	vec3 n_surf = normalize(NORMAL);
	float ndv = clamp(abs(dot(n_surf, view_dir)), 0.0, 1.0);

	vec2 para = vec2(dot(view_dir, TANGENT), -dot(view_dir, BINORMAL));
	para = clamp(para / max(ndv + 0.40, 0.40), vec2(-0.38), vec2(0.38));

	float r = oct_radius(uv_c);
	float ang = atan(uv_c.y, uv_c.x + 1e-5);
	float wedge = TAU_ / 8.0;
	float local_a = mod(ang + wedge * 0.5, wedge) - wedge * 0.5;
	float spoke_d = abs(local_a) / (wedge * 0.5);

	// 4 receding parallax octagonal iris frames inside the dark obsidian cavity.
	float r1 = sharp_line(oct_radius(uv_c + para * 0.08) - 0.84, 0.014) * 0.95;
	float r2 = sharp_line(oct_radius(uv_c + para * 0.20) - 0.60, 0.011) * 0.78;
	float r3 = sharp_line(oct_radius(uv_c + para * 0.34) - 0.38, 0.009) * 0.60;
	float r4 = sharp_line(oct_radius(uv_c + para * 0.50) - 0.18, 0.008) * 0.48;
	float spoke = (1.0 - smoothstep(0.0, 0.042, 1.0 - spoke_d)) * smoothstep(0.18, 0.88, r) * 0.55;

	vec2 p_swirl = (uv_c + para * 0.28) * 1.4;
	float rs = oct_radius(p_swirl);
	float as = atan(p_swirl.y, p_swirl.x + 1e-5) + t * 0.25 - rs * 1.35;
	float swirl = fbm(vec2(cos(as) * 2.4, sin(as) * 2.4) + p_swirl * 2.4 - vec2(0.0, t * 0.22));

	vec3 perturbed_n = normalize(vec3(cos(ang) * 0.22, sin(ang) * 0.22, 1.0));
	vec3 world_facet = normalize(
		TANGENT * perturbed_n.x + BINORMAL * perturbed_n.y + NORMAL * perturbed_n.z
	);
	NORMAL = world_facet;
	float f_ndv = clamp(abs(dot(world_facet, view_dir)), 0.0, 1.0);
	float f_fresnel = pow(1.0 - f_ndv, 3.0);

	float oct_mask = 1.0 - smoothstep(0.92, 0.985, r);
	float halo_ring = exp(-pow((r - 0.58) * 4.5, 2.0)) * (0.45 + 0.55 * swirl);
	float center_singularity = exp(-pow(oct_radius(uv_c + para * 0.42) * 5.2, 2.0));

	float hairline = clamp(r1 + r2 + r3 + r4 + spoke, 0.0, 1.0);
	float core_prism = clamp(halo_ring * 0.75 + center_singularity * 0.65, 0.0, 1.0);
	float depth_glow = clamp(swirl * smoothstep(0.95, 0.10, r) * 0.72, 0.0, 1.0);

	// Restrained desaturated mineral accent (no neon washout under AgX).
	vec3 mineral_accent = mix(vec3(0.42, 0.48, 0.58), accent_color.rgb, 0.84);
	vec3 bright_glint = mix(mineral_accent, rim_color.rgb, 0.58);
	float boost = 1.0 + selected_boost * 0.55;

	vec3 obsidian_base = mix(void_color.rgb, vec3(0.022, 0.025, 0.032), locked_amount);
	vec3 active_col = obsidian_base
		+ mineral_accent * (depth_glow * 0.22 + core_prism * 0.42) * boost
		+ mix(mineral_accent, bright_glint, 0.62) * (hairline * 0.68 + f_fresnel * 0.34) * boost;
	vec3 locked_col = vec3(0.012, 0.014, 0.019) + vec3(0.08, 0.09, 0.11) * hairline * 0.28;

	ALBEDO = mix(vec3(0.004, 0.005, 0.009), vec3(0.030, 0.033, 0.040), locked_amount);
	METALLIC = mix(0.08, 0.04, locked_amount);
	ROUGHNESS = mix(0.24, 0.78, locked_amount);
	SPECULAR = mix(0.32, 0.12, locked_amount);
	CLEARCOAT = mix(0.35, 0.0, locked_amount);
	CLEARCOAT_ROUGHNESS = 0.14;
	EMISSION = mix(active_col, locked_col, locked_amount);
	ALPHA = clamp(oct_mask * mix(0.96, 0.99, locked_amount), 0.0, 1.0);
}
