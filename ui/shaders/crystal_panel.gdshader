shader_type canvas_item;

// V3 Restrained Honed Matte Obsidian Carved Crystal Slab Shader (Control x Elden Ring)
// - Compact 4-6px precision-milled micro-beveled chamfers with analytical 8-plane normals
// - Zero metallic glare & zero rainbow RGB dispersion: cold slate-grey diffused micro-bevel shading
// - Subtle non-dispersive smoked-glass edge refraction + deep matte volcanic obsidian plateau
// - Grounded directional drop shadow + contact AO, tactile honed mineral micro-grain

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform vec2 panel_size = vec2(320.0, 100.0);
uniform float shadow_pad = 18.0;
// Corner 45-degree chamfer cuts in pixels: (TL, TR, BR, BL)
uniform vec4 corner_cuts = vec4(12.0, 4.0, 12.0, 4.0);
uniform float bevel_width : hint_range(2.5, 10.0) = 5.0;

// Restrained honed matte obsidian palette (no bright gold/silver sheen)
uniform vec4 obsidian_deep : source_color = vec4(0.036, 0.041, 0.052, 0.91);
uniform vec4 obsidian_bevel : source_color = vec4(0.095, 0.106, 0.128, 0.78);
uniform vec4 key_light_color : source_color = vec4(0.64, 0.69, 0.78, 1.0);
uniform vec4 rim_light_color : source_color = vec4(0.28, 0.34, 0.44, 1.0);
uniform vec4 accent_color : source_color = vec4(0.56, 0.45, 0.28, 1.0);
uniform vec4 edge_stone_color : source_color = vec4(0.42, 0.46, 0.54, 1.0);

uniform float refract_bevel : hint_range(0.0, 0.03) = 0.012;
uniform float refract_body : hint_range(0.0, 0.01) = 0.003;
uniform float body_blur : hint_range(0.0, 6.0) = 2.2;
uniform float inclusion_strength : hint_range(0.0, 0.3) = 0.11;
uniform float crack_seed = 3.7;
uniform float inner_groove_alpha : hint_range(0.0, 1.0) = 0.38;
uniform float highlight_boost : hint_range(0.0, 1.0) = 0.0;
uniform float accent_inlay_width : hint_range(0.0, 6.0) = 0.0;
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.78;
uniform float disabled_dim : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float voronoi_edge(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = vec2(
				hash21(n + g + vec2(1.7, 9.2)),
				hash21(n + g + vec2(8.3, 2.8))
			);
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

float chamfer_sdf(vec2 p, vec2 sz, vec4 cuts) {
	float d_l = -p.x;
	float d_r = p.x - sz.x;
	float d_t = -p.y;
	float d_b = p.y - sz.y;
	float d_box = max(max(d_l, d_r), max(d_t, d_b));

	float inv_s2 = 0.70710678;
	float d_tl = (cuts.x - (p.x + p.y)) * inv_s2;
	float d_tr = (cuts.y - ((sz.x - p.x) + p.y)) * inv_s2;
	float d_br = (cuts.z - ((sz.x - p.x) + (sz.y - p.y))) * inv_s2;
	float d_bl = (cuts.w - (p.x + (sz.y - p.y))) * inv_s2;
	return max(d_box, max(max(d_tl, d_tr), max(d_br, d_bl)));
}

void eval_chamfer_planes(
		vec2 p,
		vec2 sz,
		vec4 cuts,
		out float m1,
		out float m2,
		out vec2 n1,
		out vec2 n2) {
	float inv_s2 = 0.70710678;
	float ds[8];
	vec2 ns[8];
	ds[0] = -p.x;                                             ns[0] = vec2(-1.0, 0.0);
	ds[1] = p.x - sz.x;                                       ns[1] = vec2(1.0, 0.0);
	ds[2] = -p.y;                                             ns[2] = vec2(0.0, -1.0);
	ds[3] = p.y - sz.y;                                       ns[3] = vec2(0.0, 1.0);
	ds[4] = (cuts.x - (p.x + p.y)) * inv_s2;                  ns[4] = vec2(-inv_s2, -inv_s2);
	ds[5] = (cuts.y - ((sz.x - p.x) + p.y)) * inv_s2;         ns[5] = vec2(inv_s2, -inv_s2);
	ds[6] = (cuts.z - ((sz.x - p.x) + (sz.y - p.y))) * inv_s2; ns[6] = vec2(inv_s2, inv_s2);
	ds[7] = (cuts.w - (p.x + (sz.y - p.y))) * inv_s2;         ns[7] = vec2(-inv_s2, inv_s2);

	m1 = -1e6;
	m2 = -1e6;
	n1 = vec2(0.0, -1.0);
	n2 = vec2(-1.0, 0.0);
	for (int i = 0; i < 8; i++) {
		if (ds[i] > m1) {
			m2 = m1;
			n2 = n1;
			m1 = ds[i];
			n1 = ns[i];
		} else if (ds[i] > m2) {
			m2 = ds[i];
			n2 = ns[i];
		}
	}
}

vec3 sample_screen_soft(vec2 suv, vec2 px, float radius) {
	vec2 uv0 = clamp(suv, vec2(0.002), vec2(0.998));
	if (radius <= 0.1) {
		return texture(screen_tex, uv0).rgb;
	}
	vec2 o1 = vec2(radius, radius * 0.45) * px;
	vec2 o2 = vec2(-radius * 0.45, radius) * px;
	vec3 c = texture(screen_tex, uv0).rgb * 0.34;
	c += texture(screen_tex, clamp(uv0 + o1, vec2(0.002), vec2(0.998))).rgb * 0.165;
	c += texture(screen_tex, clamp(uv0 - o1, vec2(0.002), vec2(0.998))).rgb * 0.165;
	c += texture(screen_tex, clamp(uv0 + o2, vec2(0.002), vec2(0.998))).rgb * 0.165;
	c += texture(screen_tex, clamp(uv0 - o2, vec2(0.002), vec2(0.998))).rgb * 0.165;
	return c;
}

void fragment() {
	vec2 sz = max(panel_size, vec2(12.0, 12.0));
	vec2 total_sz = sz + vec2(shadow_pad * 2.0);
	vec2 p = UV * total_sz - vec2(shadow_pad);
	vec2 local_uv = clamp(p / sz, vec2(0.0), vec2(1.0));

	float sdf;
	float sdf2;
	vec2 n1;
	vec2 n2;
	eval_chamfer_planes(p, sz, corner_cuts, sdf, sdf2, n1, n2);

	// Grounded architectural drop shadow + tight contact AO
	float drop_sdf = chamfer_sdf(p - vec2(4.5, 7.5), sz, corner_cuts);
	float drop_shadow = (1.0 - smoothstep(-1.0, max(shadow_pad * 0.78, 5.0), drop_sdf)) * 0.48;
	float contact_ao = (1.0 - smoothstep(0.0, 4.2, sdf)) * 0.50;
	float out_shadow_a = clamp(drop_shadow + contact_ao * (1.0 - drop_shadow * 0.45), 0.0, 0.72) * shadow_strength;

	float body_mask = 1.0 - smoothstep(-0.65, 0.55, sdf);
	if (body_mask <= 0.001 && out_shadow_a <= 0.002) {
		discard;
	}

	vec4 shadow_out = vec4(0.010, 0.012, 0.018, out_shadow_a);
	if (body_mask <= 0.001) {
		COLOR = shadow_out;
	} else {
		float depth = max(-sdf, 0.0);
		float bw = min(bevel_width, min(sz.x, sz.y) * 0.30);

		// Sharp miter crease guard against opposite-edge zero-vector NaN
		float miter_gap = max(sdf - sdf2, 0.0);
		float miter_blend = smoothstep(0.0, 0.85, miter_gap);
		vec2 n_sum = n1 + n2;
		vec2 n_mid = (dot(n_sum, n_sum) > 0.01) ? normalize(n_sum) : n1;
		vec2 bevel_n2 = normalize(mix(n_mid, n1, miter_blend));
		float miter_crease = (1.0 - smoothstep(0.0, 1.25, miter_gap)) * (1.0 - smoothstep(bw - 0.8, bw + 1.2, depth));

		float in_bevel = 1.0 - smoothstep(bw - 0.8, bw + 0.7, depth);
		float outer_lip = 1.0 - smoothstep(0.6, 1.7, depth);
		float inner_ridge = 1.0 - smoothstep(0.0, 1.15, abs(depth - bw));

		// Compact 45-deg honed micro-bevel normal -> flat matte obsidian plateau
		vec3 n_lip = normalize(vec3(bevel_n2 * 0.88, 0.47));
		vec3 n_bevel = normalize(vec3(bevel_n2 * 0.74, 0.67));
		vec3 n_plateau = vec3(0.0, 0.0, 1.0);

		vec2 inc_uv = p * 0.018 + vec2(crack_seed * 1.37, crack_seed * 0.71);
		float v_edge = voronoi_edge(inc_uv * 1.6);
		float grain_fine = value_noise(p * 0.45 + vec2(crack_seed));
		float grain_coarse = value_noise(p * 0.14 + vec2(crack_seed * 0.5));

		vec3 N = mix(n_plateau, mix(n_bevel, n_lip, outer_lip * 0.5), in_bevel);
		vec2 micro_tilt = vec2(
			value_noise(p * 0.05 + vec2(1.1, 0.0)) - 0.5,
			value_noise(p * 0.05 + vec2(0.0, 1.1)) - 0.5
		) * 0.03 * (1.0 - in_bevel);
		N = normalize(N + vec3(micro_tilt, 0.0));

		// Restrained cool diffused architectural lighting (zero flashy metallic glare!)
		vec3 L_key = normalize(vec3(-0.62, -0.72, 0.52));
		vec3 L_rim = normalize(vec3(0.58, 0.62, 0.44));
		vec3 V = vec3(0.0, 0.0, 1.0);

		vec3 H_key = normalize(L_key + V);
		float spec_matte = pow(max(dot(N, H_key), 0.0), 18.0);
		float spec_crisp = pow(max(dot(N, H_key), 0.0), 64.0);
		float ndl_rim = max(dot(N, L_rim), 0.0);
		float fresnel = pow(1.0 - max(dot(N, V), 0.0), 3.2);

		// Subtle non-dispersive smoked-glass refraction (zero RGB rainbow!)
		vec2 refract_off = mix(
			micro_tilt * refract_body * 4.0 + (local_uv - vec2(0.5)) * refract_body,
			-bevel_n2 * refract_bevel * (0.8 + 0.25 * outer_lip),
			in_bevel
		);
		vec2 refr_uv = SCREEN_UV + refract_off;
		float blur_r = mix(body_blur, 1.1, in_bevel);
		vec3 bg_col = sample_screen_soft(refr_uv, SCREEN_PIXEL_SIZE, blur_r);
		// Desaturate refracted backdrop slightly so bright golden floor never makes dark obsidian look flashy
		float bg_lum = dot(bg_col, vec3(0.299, 0.587, 0.114));
		bg_col = mix(bg_col, vec3(bg_lum) * vec3(0.86, 0.90, 0.96), 0.35);

		// Deep honed volcanic matte obsidian body
		float core_thickness = smoothstep(bw * 0.3, bw * 2.5, depth);
		vec3 obs_base = mix(obsidian_bevel.rgb * 0.72, obsidian_deep.rgb, core_thickness);

		// Ultra-restrained dark mineral cleavage & honed matte stone grain
		float vein_dark = (1.0 - smoothstep(0.02, 0.13, v_edge)) * 0.45;
		obs_base = mix(obs_base, obs_base * 0.68, vein_dark * inclusion_strength * (1.0 - in_bevel * 0.5));
		obs_base += vec3(((grain_fine * 0.65 + grain_coarse * 0.35) - 0.5) * 0.020);

		// Low-contrast cold matte obsidian bevel shading (lit TL cold slate -> shadowed BR deep charcoal)
		float bevel_lit = dot(bevel_n2, normalize(vec2(-0.68, -0.73)));
		vec3 bevel_tone = mix(
			vec3(0.014, 0.017, 0.024),
			mix(obsidian_bevel.rgb * 1.25, edge_stone_color.rgb * 0.46, 0.28 + highlight_boost * 0.18),
			smoothstep(-0.70, 0.85, bevel_lit)
		);
		vec3 material_col = mix(obs_base, bevel_tone, in_bevel);

		// High matte obsidian absorption (solid carved volcanic stone feel with faint smoked edge transmission)
		float absorption = mix(obsidian_bevel.a, obsidian_deep.a, smoothstep(bw * 0.15, bw * 1.15, depth));
		absorption = clamp(absorption + disabled_dim * 0.07, 0.0, 0.97);
		vec3 col = mix(bg_col, material_col, absorption);

		// Subtle architectural vertical value falloff on plateau
		col *= mix(1.0, mix(1.04, 0.93, local_uv.y), 1.0 - in_bevel);

		// Heavily damped (~70% reduced) cool mineral micro-specular on top-left bevel ONLY
		col += key_light_color.rgb * (spec_matte * 0.08 + spec_crisp * 0.14) * in_bevel;
		col += rim_light_color.rgb * ndl_rim * 0.045 * in_bevel;
		col += mix(rim_light_color.rgb, key_light_color.rgb, smoothstep(-0.2, 0.7, bevel_lit)) * fresnel * in_bevel * 0.075;

		// Subtle milled corner miter crease (crisp geometry without bright flare)
		float miter_lit = clamp(0.25 + 0.75 * smoothstep(-0.4, 0.85, bevel_lit), 0.10, 1.0);
		col += key_light_color.rgb * miter_crease * (0.06 + 0.14 * miter_lit + highlight_boost * 0.08);

		// Subtle inner plateau bevel ridge (whisper-thin cold slate spine on TL, quiet dark turn on BR)
		float ridge_lit = smoothstep(-0.25, 0.78, bevel_lit);
		col = mix(col, col * 0.56, inner_ridge * (1.0 - ridge_lit) * 0.65);
		col += mix(edge_stone_color.rgb, key_light_color.rgb, 0.30) * inner_ridge * ridge_lit * (0.28 + highlight_boost * 0.18);

		// Quiet outer micro-rim catchlight (cold grey-slate hairline on TL, deep ink on BR)
		float outer_edge = 1.0 - smoothstep(0.0, 1.15, depth);
		float outer_lit = smoothstep(-0.15, 0.80, bevel_lit);
		col = mix(col, vec3(0.008, 0.010, 0.015), outer_edge * (1.0 - outer_lit) * 0.72);
		col += mix(edge_stone_color.rgb, key_light_color.rgb, 0.35) * outer_edge * outer_lit * (0.26 + highlight_boost * 0.18);

		// Optional ultra-restrained muted Sin-mineral recessed hairline inlay (2.5px max)
		if (accent_inlay_width > 0.1) {
			float inlay_x0 = bw + 2.0;
			float inlay_x1 = inlay_x0 + accent_inlay_width;
			float inlay_mask = smoothstep(inlay_x0 - 0.6, inlay_x0 + 0.5, p.x)
				* (1.0 - smoothstep(inlay_x1 - 0.5, inlay_x1 + 0.6, p.x))
				* smoothstep(bw + 6.0, bw + 8.0, p.y)
				* (1.0 - smoothstep(sz.y - bw - 8.0, sz.y - bw - 6.0, p.y));
			vec3 inlay_col = mix(vec3(0.10, 0.11, 0.13), accent_color.rgb, 0.62) * mix(1.05, 0.72, local_uv.y);
			col = mix(col, inlay_col, inlay_mask * 0.82);
		}

		// Restrained engraved inner hairline V-groove (carved dark TL, faint cool slate BR)
		if (inner_groove_alpha > 0.01 && min(sz.x, sz.y) > bw * 2.0 + 16.0) {
			float g_off = bw + 3.5;
			float g_d = depth - g_off;
			float g_line = 1.0 - smoothstep(0.0, 1.05, abs(g_d));
			float g_lit = smoothstep(-0.35, 0.65, -bevel_lit);
			col = mix(col, vec3(0.008, 0.010, 0.015), g_line * (1.0 - g_lit * 0.70) * inner_groove_alpha * 0.85);
			col += edge_stone_color.rgb * g_line * g_lit * inner_groove_alpha * 0.24;
		}

		// Subtle hover lift (restrained cool/Sin mineral breath, never neon)
		if (highlight_boost > 0.01) {
			col += mix(edge_stone_color.rgb, accent_color.rgb, 0.45) * highlight_boost * (0.055 + in_bevel * 0.09);
		}

		// Disabled state: deep weathered matte basalt
		if (disabled_dim > 0.01) {
			float lum = dot(col, vec3(0.299, 0.587, 0.114));
			col = mix(col, vec3(lum) * 0.56, disabled_dim * 0.82);
		}

		vec3 final_rgb = mix(shadow_out.rgb, col, body_mask);
		float final_a = clamp(body_mask + shadow_out.a * (1.0 - body_mask), 0.0, 1.0);
		COLOR = vec4(final_rgb, final_a);
	}
}
