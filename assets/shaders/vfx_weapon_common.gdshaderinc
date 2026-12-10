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

// View-angle Fresnel for crystalline edges.
float vfx_fresnel(vec3 normal_v, vec3 view_v, float power) {
	return pow(clamp(1.0 - abs(dot(normalize(normal_v), normalize(view_v))), 0.0, 1.0), power);
}

// Soft intersection against scene depth buffer to remove hard geometry clipping lines.
float vfx_depth_soft(sampler2D depth_tex, vec2 screen_uv, float frag_z, mat4 inv_proj, float soft_dist) {
	if (soft_dist <= 0.001) {
		return 1.0;
	}
	float raw_depth = texture(depth_tex, screen_uv).r;
	vec4 scene_ndc = vec4(screen_uv * 2.0 - 1.0, raw_depth, 1.0);
	vec4 scene_view = inv_proj * scene_ndc;
	float scene_z = -scene_view.z / max(scene_view.w, 0.0001);

	vec4 frag_ndc = vec4(screen_uv * 2.0 - 1.0, frag_z, 1.0);
	vec4 frag_view = inv_proj * frag_ndc;
	float cur_z = -frag_view.z / max(frag_view.w, 0.0001);

	return smoothstep(0.0, soft_dist, scene_z - cur_z);
}
