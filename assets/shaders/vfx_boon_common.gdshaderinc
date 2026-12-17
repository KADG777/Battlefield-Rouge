// Shared procedural VFX primitives for Battlefield_Rouge (Mind Freak) Boon & Cast shaders.
// Supports dual style presets:
//   style_mode = 0.0 -> Preset B-A (Physical Fluid & Obsidian Refraction)
//   style_mode = 1.0 -> Preset B-B (Ethereal Mind-Prism Surge)

const float VFX_TAU = 6.28318530718;

float vfx_hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

vec2 vfx_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float vfx_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = vfx_hash21(i);
	float b = vfx_hash21(i + vec2(1.0, 0.0));
	float c = vfx_hash21(i + vec2(0.0, 1.0));
	float d = vfx_hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float vfx_fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += a * vfx_vnoise(p);
		p = rot * p * 2.06 + vec2(1.7, 9.2);
		a *= 0.48;
	}
	return v;
}

float vfx_fbm4(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * vfx_vnoise(p);
		p = rot * p * 2.08 + vec2(2.3, 7.1);
		a *= 0.48;
	}
	return v;
}

// Animated dual-pass Voronoi returning vec2(caustic_ridge, cell_min_dist).
vec2 vfx_voronoi_caustics(vec2 p, float t) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float md1 = 8.0;
	float md2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = vfx_hash22(n + g);
			o = 0.5 + 0.46 * sin(t + VFX_TAU * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md1) {
				md2 = md1;
				md1 = d;
			} else if (d < md2) {
				md2 = d;
			}
		}
	}
	float d1 = sqrt(md1);
	float d2 = sqrt(md2);
	float ridge = 1.0 - smoothstep(0.0, 0.20, d2 - d1);
	return vec2(ridge, d1);
}

// Crisp hexagonal crystal lattice returning vec2(edge_line, cell_id_hash).
vec2 vfx_hex_grid(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	vec2 id = p - gv;
	vec2 av = abs(gv);
	float edge_dist = 0.5 - max(dot(av, normalize(r)), av.x);
	return vec2(edge_dist, vfx_hash21(id));
}

float vfx_fresnel(vec3 n, vec3 v, float power) {
	float ndv = clamp(abs(dot(normalize(n), normalize(v))), 0.0, 1.0);
	return pow(1.0 - ndv, power);
}

// Prismatic chromatic dispersion screen-space refraction.
vec3 vfx_refract_screen(sampler2D screen_tex, vec2 suv, vec2 offset, float chroma) {
	vec2 uv_r = clamp(suv + offset * (1.0 + chroma), vec2(0.002), vec2(0.998));
	vec2 uv_g = clamp(suv + offset, vec2(0.002), vec2(0.998));
	vec2 uv_b = clamp(suv + offset * (1.0 - chroma), vec2(0.002), vec2(0.998));
	float r = textureLod(screen_tex, uv_r, 0.0).r;
	float g = textureLod(screen_tex, uv_g, 0.0).g;
	float b = textureLod(screen_tex, uv_b, 0.0).b;
	return vec3(r, g, b);
}

// Saturated Hades-style jewel prism spectrum for Preset B-B (AgX-safe, avoids pastel white washout).
vec3 vfx_prism_spectrum(float phase) {
	vec3 raw = 0.5 + 0.5 * cos(VFX_TAU * (vec3(1.0) * phase + vec3(0.00, 0.33, 0.67)));
	return pow(clamp(raw, vec3(0.02), vec3(1.0)), vec3(1.55)) * 1.15;
}

// 4-stop blackbody / elemental thermal hue-shift ramp (18-40 deg warm-cool shift across heat decay).
vec3 vfx_thermal_shift_ramp(float heat, vec3 char_col, vec3 outer_col, vec3 mid_col, vec3 core_col, float hdr_peak) {
	float h = clamp(heat, 0.0, 1.0);
	vec3 c01 = mix(char_col, outer_col, smoothstep(0.0, 0.32, h));
	vec3 c12 = mix(c01, mid_col, smoothstep(0.28, 0.68, h));
	vec3 col = mix(c12, core_col, smoothstep(0.64, 0.98, h));
	float energy = mix(0.28, hdr_peak, pow(h, 2.05));
	return col * energy;
}

// Four-realm elemental thermal ramp (0=Sloth, 1=Wrath, 2=Fear, 3=Sorrow).
vec3 vfx_realm_thermal_ramp(float heat, int realm_id, float hdr_peak) {
	if (realm_id == 1) {
		return vfx_thermal_shift_ramp(heat,
			vec3(0.14, 0.02, 0.015), vec3(0.95, 0.22, 0.04),
			vec3(1.0, 0.72, 0.14), vec3(1.0, 0.99, 0.93), hdr_peak);
	} else if (realm_id == 2) {
		return vfx_thermal_shift_ramp(heat,
			vec3(0.04, 0.02, 0.11), vec3(0.32, 0.14, 0.78),
			vec3(0.76, 0.54, 1.0), vec3(0.97, 0.95, 1.0), hdr_peak);
	} else if (realm_id == 3) {
		return vfx_thermal_shift_ramp(heat,
			vec3(0.015, 0.05, 0.09), vec3(0.06, 0.28, 0.82),
			vec3(0.34, 0.88, 1.0), vec3(0.94, 0.99, 1.0), hdr_peak);
	}
	return vfx_thermal_shift_ramp(heat,
		vec3(0.09, 0.055, 0.025), vec3(0.68, 0.36, 0.06),
		vec3(1.0, 0.74, 0.22), vec3(1.0, 0.98, 0.90), hdr_peak);
}

// Reverse-Z linear view-space depth delta (scene_z - frag_z, meters).
// Uses pure GLSL parameters so both spatial and canvas_item includes compile cleanly.
float vfx_depth_delta(sampler2D depth_tex, vec2 screen_uv, float frag_z, mat4 inv_proj) {
	float raw_depth = texture(depth_tex, clamp(screen_uv, vec2(0.001), vec2(0.999))).r;
	if (raw_depth <= 0.00001) {
		return 10000.0;
	}
	vec2 ndc_xy = screen_uv * 2.0 - 1.0;
	vec4 scene_view = inv_proj * vec4(ndc_xy, raw_depth, 1.0);
	vec4 frag_view = inv_proj * vec4(ndc_xy, frag_z, 1.0);
	float scene_w = abs(scene_view.w);
	float frag_w = abs(frag_view.w);
	if (scene_w <= 0.00001 || frag_w <= 0.00001) {
		return 10000.0;
	}
	float scene_z = -scene_view.z / scene_w;
	float cur_z = -frag_view.z / frag_w;
	return scene_z - cur_z;
}

// Standard Reverse-Z soft intersection against scene depth buffer (zero hard floor).
float vfx_depth_soft(sampler2D depth_tex, vec2 screen_uv, float frag_z, mat4 inv_proj, float soft_dist) {
	if (soft_dist <= 0.001) {
		return 1.0;
	}
	float diff = vfx_depth_delta(depth_tex, screen_uv, frag_z, inv_proj);
	return smoothstep(0.0, soft_dist, diff);
}

// Sharp glowing contact rim where shields/domes/waves intersect floor or pillars.
float vfx_intersection_rim(sampler2D depth_tex, vec2 screen_uv, float frag_z, mat4 inv_proj, float rim_width, float sharpness) {
	if (rim_width <= 0.001) {
		return 0.0;
	}
	float diff = vfx_depth_delta(depth_tex, screen_uv, frag_z, inv_proj);
	float band = 1.0 - smoothstep(0.0, rim_width, max(diff, 0.0));
	float front_mask = smoothstep(-0.02, 0.0, diff);
	return pow(clamp(band * front_mask, 0.0, 1.0), max(sharpness, 0.5));
}
