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

// Studio-calibrated dark temple specular reflection for glossy obsidian/wet crystal.
float vfx_studio_glint(vec3 dir) {
	float top_key = smoothstep(0.60, 0.72, dir.y) * 1.15;
	float warm_key = pow(max(dot(dir, normalize(vec3(0.48, 0.68, 0.55))), 0.0), 32.0) * 2.8;
	float cool_rim = pow(max(dot(dir, normalize(vec3(-0.78, 0.28, -0.56))), 0.0), 22.0) * 1.7;
	float horizon = smoothstep(0.02, 0.07, dir.y) * (1.0 - smoothstep(0.10, 0.16, dir.y)) * 0.9;
	return top_key + warm_key + cool_rim + horizon;
}
