// Shared procedural noise, AgX-calibrated HDR temperature ramps, electric arc
// ridges, prism fresnel dispersion, and depth-soft fading for Mind Freak weapon VFX.

float vfx_hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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

float vfx_fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.52;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += amp * vfx_vnoise(p);
		p = rot * p * 2.07 + vec2(13.7, 7.3);
		amp *= 0.48;
	}
	return v;
}

float vfx_ridged(vec2 p) {
	float n = vfx_fbm(p);
	float r = 1.0 - abs(n * 2.0 - 1.0);
	return r * r;
}

// Voronoi edge distance (returns 0 near crack boundary, >0 inside cells).
float vfx_voronoi_edge(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = vfx_hash22(n + g);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return sqrt(d2) - sqrt(d1);
}

// AgX-calibrated 3-stop HDR thermal gradient:
//   t = 0.0 -> outer prism/ember rim (saturated, low energy)
//   t = 0.5 -> mid energetic body (vibrant, enters AgX bloom cleanly)
//   t = 1.0 -> incandescent white-hot core (high HDR desaturates naturally in AgX, never pink)
vec3 vfx_hdr_ramp(float t, vec3 outer_col, vec3 mid_col, vec3 core_col, float hdr_peak) {
	float c = clamp(t, 0.0, 1.0);
	vec3 low_to_mid = mix(outer_col, mid_col, smoothstep(0.0, 0.55, c));
	vec3 col = mix(low_to_mid, core_col, smoothstep(0.45, 0.96, c));
	float energy = mix(0.65, hdr_peak, pow(c, 1.85));
	return col * energy;
}

// 4-stop blackbody / elemental thermal hue-shift ramp (18-40 deg warm-cool shift across heat decay):
//   0.0 -> char_col (deep soot/charcoal anchor) -> outer_col -> mid_col -> core_col (white-hot HDR)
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
		// Wrath: dark char red -> molten orange -> bright gold -> incandescent white
		return vfx_thermal_shift_ramp(heat,
			vec3(0.14, 0.02, 0.015), vec3(0.95, 0.22, 0.04),
			vec3(1.0, 0.72, 0.14), vec3(1.0, 0.99, 0.93), hdr_peak);
	} else if (realm_id == 2) {
		// Fear: deep indigo-black -> royal indigo -> pale violet -> incandescent white
		return vfx_thermal_shift_ramp(heat,
			vec3(0.04, 0.02, 0.11), vec3(0.32, 0.14, 0.78),
			vec3(0.76, 0.54, 1.0), vec3(0.97, 0.95, 1.0), hdr_peak);
	} else if (realm_id == 3) {
		// Sorrow: abyssal teal-black -> deep cobalt -> ice cyan -> incandescent white
		return vfx_thermal_shift_ramp(heat,
			vec3(0.015, 0.05, 0.09), vec3(0.06, 0.28, 0.82),
			vec3(0.34, 0.88, 1.0), vec3(0.94, 0.99, 1.0), hdr_peak);
	}
	// Sloth (default 0): dark bronze-black -> burnished bronze -> warm amber -> incandescent white
	return vfx_thermal_shift_ramp(heat,
		vec3(0.09, 0.055, 0.025), vec3(0.68, 0.36, 0.06),
		vec3(1.0, 0.74, 0.22), vec3(1.0, 0.98, 0.90), hdr_peak);
}

// View-angle Fresnel for crystalline edges.
float vfx_fresnel(vec3 normal_v, vec3 view_v, float power) {
	return pow(clamp(1.0 - abs(dot(normalize(normal_v), normalize(view_v))), 0.0, 1.0), power);
}

// Reverse-Z linear view-space depth delta (scene_z - frag_z, meters).
// NaN-safe for empty sky (raw_depth -> 0), near-plane, and orthographic matrices.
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

// Sharp glowing contact rim where transparent VFX intersects world geometry.
float vfx_intersection_rim(sampler2D depth_tex, vec2 screen_uv, float frag_z, mat4 inv_proj, float rim_width, float sharpness) {
	if (rim_width <= 0.001) {
		return 0.0;
	}
	float diff = vfx_depth_delta(depth_tex, screen_uv, frag_z, inv_proj);
	float band = 1.0 - smoothstep(0.0, rim_width, max(diff, 0.0));
	float front_mask = smoothstep(-0.02, 0.0, diff);
	return pow(clamp(band * front_mask, 0.0, 1.0), max(sharpness, 0.5));
}
