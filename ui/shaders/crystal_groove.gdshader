shader_type canvas_item;

// V3 Restrained Honed Matte Obsidian Carved Groove & Frosted Continuous Bar Shader
// - True physical concave carved channel gouged into matte obsidian:
//   deep top-left inner wall shadow + restrained cold-slate bottom-right chiseled catchlight lip
// - bar_mode = 1.0: continuous zero-segment frosted matte crystal fill (no neon tube glow!),
//   subtle slanted wedge cut, restrained damage melt trail, overhanging top-left shadow,
//   and barely-there 6-8% satin crystal seal cover
// - bar_mode = 0.0: deep matte carved socket / recessed stat trough

uniform vec2 panel_size = vec2(260.0, 22.0);
uniform vec4 corner_cuts = vec4(5.0, 2.0, 5.0, 2.0);
uniform float wall_width : hint_range(1.5, 8.0) = 3.4;

uniform float bar_mode : hint_range(0.0, 1.0) = 1.0;
uniform float fill_frac : hint_range(0.0, 1.0) = 0.74;
uniform float trail_frac : hint_range(0.0, 1.0) = 0.86;
uniform float tip_skew : hint_range(-16.0, 16.0) = 7.0;

uniform vec4 bed_color : source_color = vec4(0.016, 0.019, 0.026, 0.97);
uniform vec4 fill_core_color : source_color = vec4(0.62, 0.21, 0.23, 1.0);
uniform vec4 fill_edge_color : source_color = vec4(0.36, 0.11, 0.13, 1.0);
uniform vec4 trail_color : source_color = vec4(0.76, 0.56, 0.44, 0.88);
uniform vec4 lip_light_color : source_color = vec4(0.44, 0.49, 0.58, 1.0);
uniform vec4 lip_accent_color : source_color = vec4(0.32, 0.36, 0.44, 1.0);
uniform float cover_glass_alpha : hint_range(0.0, 0.3) = 0.07;
uniform float active_glow : hint_range(0.0, 1.0) = 0.0;
uniform float notch_count : hint_range(0.0, 6.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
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

void fragment() {
	vec2 sz = max(panel_size, vec2(8.0, 8.0));
	float pad = 2.0;
	vec2 total_sz = sz + vec2(pad * 2.0);
	vec2 p = UV * total_sz - vec2(pad);

	float sdf;
	float sdf2;
	vec2 n1;
	vec2 n2;
	eval_chamfer_planes(p, sz, corner_cuts, sdf, sdf2, n1, n2);

	// Guard opposite-edge n1 + n2 == 0 against NaN
	float miter_gap = max(sdf - sdf2, 0.0);
	vec2 n_sum = n1 + n2;
	vec2 n_mid = (dot(n_sum, n_sum) > 0.01) ? normalize(n_sum) : n1;
	vec2 out_n2 = normalize(mix(n_mid, n1, smoothstep(0.0, 0.85, miter_gap)));
	float miter_crease = 1.0 - smoothstep(0.0, 1.15, miter_gap);

	vec2 L2 = normalize(vec2(-0.68, -0.73));
	float concave_lit = dot(out_n2, -L2);

	// Subtle honed stone outer bottom-right catchlight lip (matte, never bright metallic)
	if (sdf > 0.55) {
		float lip_band = (1.0 - smoothstep(0.4, 1.8, sdf));
		float lit_lip = smoothstep(0.08, 0.85, concave_lit);
		float dark_lip = smoothstep(0.08, 0.85, -concave_lit);
		vec3 lip_c = mix(vec3(0.008, 0.010, 0.015), mix(lip_light_color.rgb, lip_accent_color.rgb, 0.35), lit_lip);
		float lip_a = lip_band * max(lit_lip * (0.38 + active_glow * 0.16), dark_lip * 0.52);
		if (lip_a <= 0.004) {
			discard;
		}
		COLOR = vec4(lip_c, lip_a);
	} else {
		float inside_mask = 1.0 - smoothstep(-0.65, 0.55, sdf);
		float depth = max(-sdf, 0.0);
		float ww = min(wall_width, min(sz.x, sz.y) * 0.36);

		float on_wall = 1.0 - smoothstep(ww - 0.8, ww + 0.6, depth);
		float wall_floor_seam = 1.0 - smoothstep(0.0, 1.15, abs(depth - ww));

		float bed_grain = (value_noise(vec2(p.x * 0.12, p.y * 0.50)) - 0.5) * 0.022;
		vec3 col = bed_color.rgb + vec3(bed_grain);

		// Deep overhanging cavity shadow cast from top & left obsidian walls onto interior floor/bar
		float top_overhang = 1.0 - smoothstep(ww - 0.5, ww + 5.5, p.y);
		float left_overhang = 1.0 - smoothstep(ww - 0.5, ww + 5.5, p.x);
		float bot_bounce = 1.0 - smoothstep(ww - 0.5, ww + 4.0, sz.y - p.y);
		float overhang_shadow = clamp(max(top_overhang, left_overhang * 0.82), 0.0, 1.0);

		if (bar_mode > 0.5) {
			// Continuous zero-segment matte frosted mineral energy channel
			float inner_w = max(sz.x - ww * 2.0, 1.0);
			float inner_h = max(sz.y - ww * 2.0, 1.0);
			float y_in = clamp((p.y - ww) / inner_h, 0.0, 1.0);

			float skew_shift = (0.5 - y_in) * tip_skew;
			float x_in = (p.x - ww + skew_shift) / inner_w;
			float px_step = 1.15 / inner_w;

			float fill_mask = 1.0 - smoothstep(fill_frac - px_step, fill_frac + px_step, x_in);
			float trail_mask = (1.0 - smoothstep(trail_frac - px_step, trail_frac + px_step, x_in)) * (1.0 - fill_mask);

			// Matte frosted mineral depth: subtle vertical tone gradation + tactile mineral micro-grain (ZERO neon tube!)
			float soft_core = exp(-pow((y_in - 0.46) * 2.2, 2.0));
			float frosted_grain = (value_noise(p * 0.38) - 0.5) * 0.075
				+ (value_noise(vec2(p.x * 0.07, p.y * 0.18)) - 0.5) * 0.06;
			float longitudinal = mix(0.88, 1.08, clamp(x_in / max(fill_frac, 0.01), 0.0, 1.0));

			vec3 energy_col = mix(fill_edge_color.rgb, fill_core_color.rgb, 0.35 + soft_core * 0.52);
			energy_col *= longitudinal * (0.94 + frosted_grain);
			// Crisp restrained wedge cut lip (tinted mineral edge, never blown-out white)
			float tip_crest = (1.0 - smoothstep(0.0, 3.8 / inner_w, abs(x_in - fill_frac))) * step(x_in, fill_frac + px_step * 1.5) * step(0.01, fill_frac);
			energy_col += fill_core_color.rgb * tip_crest * 0.34;

			// Restrained matte damage melt trail
			vec3 trail_c = mix(trail_color.rgb * 0.62, trail_color.rgb * 0.96, 0.35 + soft_core * 0.45 + frosted_grain);

			// Barely perceptible local bleed onto adjacent dark stone bed
			float front_pos = max(fill_frac, trail_frac);
			float bed_glow = exp(-max(x_in - front_pos, 0.0) * 22.0) * (1.0 - max(fill_mask, trail_mask)) * step(0.01, front_pos);
			col += fill_edge_color.rgb * bed_glow * 0.08;

			col = mix(col, trail_c, trail_mask * trail_color.a);
			col = mix(col, energy_col, fill_mask);

			// Physical top-left overhang shadow cast across the recessed matte bar
			col *= mix(1.0, 0.48, overhang_shadow * 0.82);
			col += lip_light_color.rgb * bot_bounce * 0.035;

			// Whisper-subtle matte satin cover glass seal (5-8% opacity, zero bright white stripe)
			float glass_band = smoothstep(0.06, 0.22, y_in) * (1.0 - smoothstep(0.36, 0.52, y_in));
			float diag_glint = smoothstep(0.24, 0.26, (p.x - p.y * 1.35) / max(sz.x, 1.0))
				* (1.0 - smoothstep(0.30, 0.33, (p.x - p.y * 1.35) / max(sz.x, 1.0)));
			col += vec3(0.76, 0.80, 0.88) * (glass_band * 0.18 + diag_glint * 0.22) * cover_glass_alpha;

			// Subtle dark-etched phase ticks on the matte cover (Boss bar 25/50/75%)
			if (notch_count > 0.5) {
				float seg_x = (p.x - ww) / inner_w;
				float tick_pos = fract(seg_x * notch_count);
				float near_tick = min(tick_pos, 1.0 - tick_pos) * (inner_w / notch_count);
				float not_ends = step(0.06, seg_x) * step(seg_x, 0.94);
				float tick_mark = (1.0 - smoothstep(0.35, 1.0, near_tick)) * not_ends * (1.0 - smoothstep(0.20, 0.34, y_in));
				col = mix(col, vec3(0.02, 0.024, 0.032), tick_mark * 0.58);
			}
		} else {
			// Deep matte carved obsidian well / stat chip trough
			float center_tint = exp(-length((p / sz - vec2(0.5)) * vec2(1.4, 1.8)) * 1.7);
			col += lip_accent_color.rgb * center_tint * (0.025 + active_glow * 0.09);
			col *= mix(1.0, 0.52, overhang_shadow * 0.85);
		}

		// Concave 3D honed stone inner walls (deep dark TL, cool muted slate BR)
		vec3 N_wall = normalize(vec3(-out_n2 * 0.82, 0.57));
		vec3 L_key = normalize(vec3(-0.62, -0.72, 0.52));
		vec3 V = vec3(0.0, 0.0, 1.0);
		vec3 H_key = normalize(L_key + V);
		float w_ndl = max(dot(N_wall, L_key), 0.0);
		float w_spec = pow(max(dot(N_wall, H_key), 0.0), 28.0);

		vec3 wall_dark = vec3(0.009, 0.011, 0.016);
		vec3 wall_lit = mix(vec3(0.09, 0.105, 0.13), mix(lip_accent_color.rgb, lip_light_color.rgb, 0.62), 0.42 + active_glow * 0.14);
		vec3 wall_col = mix(wall_dark, wall_lit, smoothstep(0.06, 0.88, w_ndl));
		wall_col += lip_light_color.rgb * w_spec * (0.12 + active_glow * 0.08);
		wall_col += lip_light_color.rgb * smoothstep(-0.2, 0.8, concave_lit) * miter_crease * 0.10;

		col = mix(col, wall_col, on_wall);

		// Crisp dark bottom crease where concave wall meets recessed bed
		float seam_dark = 1.0 - smoothstep(-0.2, 0.7, concave_lit);
		col = mix(col, vec3(0.005, 0.006, 0.010), wall_floor_seam * (0.48 + 0.36 * seam_dark));

		// Subtle outer carved rim edge (dark TL turn-in, restrained matte slate BR lip)
		float outer_rim = 1.0 - smoothstep(0.0, 1.15, depth);
		float rim_lit = smoothstep(0.05, 0.85, concave_lit);
		col = mix(col, vec3(0.006, 0.007, 0.011), outer_rim * (1.0 - rim_lit) * 0.82);
		col += mix(lip_light_color.rgb, lip_accent_color.rgb, 0.25) * outer_rim * rim_lit * (0.42 + active_glow * 0.18);

		COLOR = vec4(col, inside_mask * bed_color.a);
	}
}
