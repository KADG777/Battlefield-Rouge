vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

vec2 voronoi_plane_crack(vec3 p) {
	vec3 ip = floor(p);
	vec3 fp = fract(p);
	vec3 mr = vec3(0.0);
	vec3 mg = vec3(0.0);
	float md = 8.0;
	vec3 best_h = vec3(0.0);
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 h = hash33(ip + g);
				vec3 r = g + (0.14 + 0.72 * h) - fp;
				float d = dot(r, r);
				if (d < md) {
					md = d;
					mr = r;
					mg = g;
					best_h = h;
				}
			}
		}
	}
	float edge_d = 8.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = mg + vec3(float(x), float(y), float(z));
				vec3 h = hash33(ip + g);
				vec3 r = g + (0.14 + 0.72 * h) - fp;
				vec3 diff = r - mr;
				if (dot(diff, diff) > 0.0001) {
					edge_d = min(edge_d, dot(0.5 * (mr + r), normalize(diff)));
				}
			}
		}
	}
	return vec2(edge_d, fract(best_h.x * 17.3 + best_h.y * 31.7 + best_h.z * 11.1));
}

vec2 eval_crystal_fissure(vec3 rp, float level_f, float region) {
	if (level_f < 0.5 || region <= 0.001) {
		return vec2(0.0);
	}
	float t = clamp((level_f - 1.0) / 3.0, 0.0, 1.0);

	vec3 p_macro = rp * vec3(10.5, 8.0, 10.5);
	vec3 p_micro = rp * vec3(24.0, 19.0, 24.0) + vec3(4.2, -2.7, 1.9);

	vec2 v1 = voronoi_plane_crack(p_macro);
	vec2 v2 = voronoi_plane_crack(p_micro);

	float macro_gate = smoothstep(mix(0.62, 0.25, t), mix(0.85, 0.55, t), v1.y);
	float near_macro = 1.0 - smoothstep(0.02, mix(0.12, 0.28, t), v1.x);
	float micro_gate = near_macro * smoothstep(mix(0.55, 0.18, t), 0.78, v2.y);

	float w1 = mix(0.006, 0.015, t) * (0.35 + 0.65 * macro_gate);
	float w2 = mix(0.004, 0.010, t) * micro_gate;
	float aa1 = max(fwidth(v1.x) * 0.75, 0.0015);
	float aa2 = max(fwidth(v2.x) * 0.75, 0.0015);

	float c1 = (1.0 - smoothstep(w1 * 0.35, w1 + aa1, v1.x)) * step(0.05, macro_gate);
	float c2 = (1.0 - smoothstep(w2 * 0.35, w2 + aa2, v2.x)) * step(0.05, micro_gate) * 0.78;
	float crack = clamp(max(c1, c2), 0.0, 1.0) * region;

	float g1 = smoothstep(w1 * 0.5, w1 + aa1 * 1.2, v1.x)
		* (1.0 - smoothstep(w1 + aa1 * 1.2, w1 * 3.8 + aa1 * 2.5, v1.x)) * macro_gate;
	float g2 = smoothstep(w2 * 0.5, w2 + aa2 * 1.2, v2.x)
		* (1.0 - smoothstep(w2 + aa2 * 1.2, w2 * 3.5 + aa2 * 2.0, v2.x)) * micro_gate * 0.65;
	float glint = clamp(g1 + g2, 0.0, 1.0) * region;

	return vec2(crack, glint);
}
