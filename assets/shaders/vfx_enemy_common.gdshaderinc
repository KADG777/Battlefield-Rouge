// Shared procedural optics & noise library for Mind Freak Enemy & Boss VFX.
// Zero external texture dependencies; tuned for Godot 4.7.2 Forward+ AgX.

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

float vfx_hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vfx_vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = vfx_hash21(i);
	float b = vfx_hash21(i + vec2(1.0, 0.0));
	float c = vfx_hash21(i + vec2(0.0, 1.0));
	float d = vfx_hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float vfx_vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = vfx_hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = vfx_hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = vfx_hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = vfx_hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = vfx_hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = vfx_hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = vfx_hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = vfx_hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);
	return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

float vfx_fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * vfx_vnoise2(p);
		p = rot * p * 2.06 + vec2(1.9, 7.3);
		a *= 0.48;
	}
	return v;
}

float vfx_fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.54;
	for (int i = 0; i < 3; i++) {
		v += a * vfx_vnoise3(p);
		p = p * 2.04 + vec3(3.1, 5.7, 2.3);
		a *= 0.46;
	}
	return v;
}

// Returns vec2(nearest_cell_dist, crack_edge_dist) for volcanic cracks,
// water caustics, amber bubbles, and crystal fractures.
vec2 vfx_voronoi2(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float md1 = 8.0;
	float md2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = vfx_hash22(n + g);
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
	return vec2(d1, d2 - d1);
}

vec3 vfx_flat_facet_normal(vec3 frag_vertex, vec3 frag_normal) {
	vec3 dpdx = dFdx(frag_vertex);
	vec3 dpdy = dFdy(frag_vertex);
	vec3 geo = cross(dpdy, dpdx);
	float area = length(geo);
	vec3 n = area > length(dpdx) * length(dpdy) * 0.00001
		? geo / area : normalize(frag_normal);
	if (dot(n, frag_normal) < 0.0) {
		n = -n;
	}
	return n;
}

float vfx_fresnel(float ndv, float power_val) {
	return pow(clamp(1.0 - ndv, 0.0, 1.0), power_val);
}

// Restrained dark-temple specular accent (70% reduction from legacy studio glint
// so enemy materials respond primarily to real ReflectionProbe & arena lighting).
const float VFX_STUDIO_GLINT_SCALE = 0.30;

float vfx_studio_glint(vec3 dir) {
	float top_key = smoothstep(0.60, 0.72, dir.y) * 1.15;
	float warm_key = pow(max(dot(dir, normalize(vec3(0.48, 0.68, 0.55))), 0.0), 32.0) * 2.8;
	float cool_rim = pow(max(dot(dir, normalize(vec3(-0.78, 0.28, -0.56))), 0.0), 22.0) * 1.7;
	float horizon = smoothstep(0.02, 0.07, dir.y) * (1.0 - smoothstep(0.10, 0.16, dir.y)) * 0.9;
	return (top_key + warm_key + cool_rim + horizon) * VFX_STUDIO_GLINT_SCALE;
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

// Sharp glowing contact rim where enemy shields/shockwaves intersect floor or pillars.
float vfx_intersection_rim(sampler2D depth_tex, vec2 screen_uv, float frag_z, mat4 inv_proj, float rim_width, float sharpness) {
	if (rim_width <= 0.001) {
		return 0.0;
	}
	float diff = vfx_depth_delta(depth_tex, screen_uv, frag_z, inv_proj);
	float band = 1.0 - smoothstep(0.0, rim_width, max(diff, 0.0));
	float front_mask = smoothstep(-0.02, 0.0, diff);
	return pow(clamp(band * front_mask, 0.0, 1.0), max(sharpness, 0.5));
}
