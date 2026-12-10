shader_type spatial;
render_mode depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Sorrow Ultra-1 Tidal Monument Stone Shader (Control x Elden Ring x Sunken Basilica)
// Extends Mind Monument Stone (5-step POM masonry, 512px mineral maps, UV-Jacobian
// carved architectural bevels & panel frames, brittle joint-anchored cracks) with:
// 1) Physical tidal waterline capillary wetting (matte dry chiseled stone -> wet mirror basalt)
// 2) Animated shallow-water caustic shimmer near the meniscus
// 3) Vertical rain-erosion runoff streaks contrasting matte upper masonry
// 4) Balanced vertex-color mineral hierarchy preservation

uniform bool is_floor = false;
uniform bool carved_frame_enabled = true;
uniform bool court_inlay_enabled = false;
uniform bool use_vertex_tint = true;
uniform float vertex_tint_strength : hint_range(0.0, 1.0) = 0.38;
uniform float crack_density : hint_range(0.0, 1.0) = 0.34;

uniform sampler2D micro_normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D micro_height_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D mineral_vein_tex : repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec4 stone_albedo : source_color = vec4(0.46, 0.51, 0.56, 1.0);
uniform vec4 dark_albedo : source_color = vec4(0.055, 0.075, 0.105, 1.0);
uniform vec4 inlay_metal : source_color = vec4(0.56, 0.64, 0.70, 1.0);
uniform vec4 crystal_glint_color : source_color = vec4(0.76, 0.89, 0.98, 1.0);
uniform vec3 sun_direction = vec3(-0.48, 0.44, -0.76);

// Physical Sorrow tidal wetness & erosion controls
uniform float water_level = 0.14;
uniform float wetness : hint_range(0.0, 1.0) = 1.0;
uniform float wet_band_height = 0.92;
uniform float wet_roughness : hint_range(0.05, 0.35) = 0.11;
uniform float dry_roughness : hint_range(0.55, 0.95) = 0.83;
uniform float rain_streak_strength : hint_range(0.0, 1.0) = 0.62;
uniform vec4 wet_tint : source_color = vec4(0.32, 0.40, 0.47, 1.0);
uniform vec4 caustic_color : source_color = vec4(0.48, 0.72, 0.84, 1.0);
uniform float caustic_strength : hint_range(0.0, 1.0) = 0.24;
uniform float inlay_emission_strength : hint_range(0.0, 0.5) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec3 v_vert_color;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float brittle_zigzag(float t, float seed) {
	float i = floor(t);
	float f = fract(t);
	return mix(hash21(vec2(i, seed)) - 0.5, hash21(vec2(i + 1.0, seed)) - 0.5, f);
}

vec2 brittle_crack_seg(vec2 p, vec2 a, vec2 b, float seed, float jaggedness) {
	vec2 ba = b - a;
	float len_ab = max(length(ba), 0.001);
	vec2 dir = ba / len_ab;
	vec2 perp = vec2(-dir.y, dir.x);
	float t = clamp(dot(p - a, dir) / len_ab, 0.0, 1.0);
	float env = clamp(min(t * 4.0, (1.0 - t) * 4.0), 0.0, 1.0);
	float kink = brittle_zigzag(t * 5.0 + seed * 3.1, seed) * 0.65
		+ brittle_zigzag(t * 13.0 - seed * 7.3, seed + 19.7) * 0.27
		+ brittle_zigzag(t * 27.0 + seed * 11.9, seed + 41.3) * 0.08;
	vec2 closest = a + dir * (t * len_ab) + perp * (kink * jaggedness * env);
	return vec2(length(p - closest), t);
}

float eval_relief_height(vec2 p2, vec2 tile_size, bool floor_mode) {
	vec2 tc = p2 / tile_size;
	if (!floor_mode) {
		tc.x += floor(tc.y) * 0.5;
	}
	vec2 f = fract(tc);
	vec2 de = min(f, 1.0 - f) * tile_size;
	float seam_d = min(de.x, de.y);
	float joint_h = smoothstep(0.010, 0.055, seam_d);
	float micro_h = texture(micro_height_tex, p2 * 0.28).r;
	return joint_h * (0.76 + 0.24 * micro_h);
}

float eval_caustic(vec2 p, float t) {
	vec2 a = p * 3.8 + vec2(t * 0.22, -t * 0.15);
	vec2 b = p * 5.4 - vec2(t * 0.17, t * 0.26);
	float w1 = abs(sin(a.x * 2.4 + sin(a.y * 2.1 + t * 0.7)) * cos(a.y * 2.2 - cos(a.x * 1.9)));
	float w2 = abs(sin(b.x * 2.9 - cos(b.y * 2.5 - t * 0.5)) * cos(b.y * 2.7 + sin(b.x * 2.3)));
	float net = 1.0 - min(w1, w2);
	return pow(clamp(net, 0.0, 1.0), 7.5);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_vert_color = COLOR.rgb;
}

void fragment() {
	vec3 nw = normalize(v_world_normal);
	vec3 abs_n = abs(nw);

	vec2 p2;
	vec3 t_axis;
	vec3 b_axis;
	if (abs_n.y >= abs_n.x && abs_n.y >= abs_n.z) {
		p2 = v_world_pos.xz;
		t_axis = vec3(1.0, 0.0, 0.0);
		b_axis = vec3(0.0, 0.0, 1.0);
	} else if (abs_n.x >= abs_n.z) {
		p2 = v_world_pos.zy;
		t_axis = vec3(0.0, 0.0, 1.0);
		b_axis = vec3(0.0, 1.0, 0.0);
	} else {
		p2 = v_world_pos.xy;
		t_axis = vec3(1.0, 0.0, 0.0);
		b_axis = vec3(0.0, 1.0, 0.0);
	}

	vec3 v_world = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float cam_dist = distance(CAMERA_POSITION_WORLD, v_world_pos);
	float detail_fade = 1.0 - smoothstep(32.0, 92.0, cam_dist);

	// Analytic world-space box-face bevels & carved architectural reveal frames
	vec3 dpdx = dFdx(v_world_pos);
	vec3 dpdy = dFdy(v_world_pos);
	vec2 duvdx = dFdx(UV);
	vec2 duvdy = dFdy(UV);
	float det = duvdx.x * duvdy.y - duvdx.y * duvdy.x;

	vec3 bevel_tilt = vec3(0.0);
	float edge_mask = 0.0;
	float panel_recess = 0.0;
	float panel_frame_groove = 0.0;
	float panel_fillet = 0.0;
	vec3 frame_tilt = vec3(0.0);

	if (abs(det) > 1e-6) {
		vec3 dpdU = (dpdx * duvdy.y - dpdy * duvdx.y) / det;
		vec3 dpdV = (dpdy * duvdx.x - dpdx * duvdy.x) / det;
		float lenU = clamp(length(dpdU), 0.05, 80.0);
		float lenV = clamp(length(dpdV), 0.05, 80.0);
		float du_m = min(UV.x, 1.0 - UV.x) * lenU;
		float dv_m = min(UV.y, 1.0 - UV.y) * lenV;
		float edge_m = min(du_m, dv_m);
		float min_face = min(lenU, lenV);

		float bw = min(0.048, min_face * 0.20);
		float wu = 1.0 - smoothstep(0.0, bw, du_m);
		float wv = 1.0 - smoothstep(0.0, bw, dv_m);
		float su = UV.x < 0.5 ? -1.0 : 1.0;
		float sv = UV.y < 0.5 ? -1.0 : 1.0;
		vec3 dirU = normalize(dpdU);
		vec3 dirV = normalize(dpdV);
		bevel_tilt = (dirU * (su * wu) + dirV * (sv * wv)) * 0.58;
		edge_mask = clamp(max(wu, wv), 0.0, 1.0);

		if (carved_frame_enabled && !is_floor && min_face > 0.92) {
			float inset_d = 0.14;
			float groove_d = abs(edge_m - inset_d);
			float aa_g = max(fwidth(edge_m), 0.004);
			panel_frame_groove = 1.0 - smoothstep(0.008, 0.024 + aa_g, groove_d);
			panel_fillet = 1.0 - smoothstep(0.003, 0.011 + aa_g, abs(edge_m - (inset_d + 0.028)));
			panel_recess = smoothstep(inset_d - 0.01, inset_d + 0.03, edge_m);
			float f_slope = (1.0 - smoothstep(0.006, 0.036 + aa_g, groove_d)) * sign(edge_m - inset_d);
			vec3 f_dir = du_m < dv_m ? (dirU * (-su)) : (dirV * (-sv));
			frame_tilt = f_dir * (f_slope * 0.48);
		}
	}

	// 5-step Parallax Occlusion Mapping for masonry seams & chiseled depth
	vec2 tile_size = is_floor ? vec2(2.6, 2.6) : vec2(2.30, 1.15);
	vec2 v_tan = vec2(dot(v_world, t_axis), dot(v_world, b_axis));
	float v_dot_n = max(abs(dot(v_world, nw)), 0.25);
	vec2 pom_dir = (v_tan / v_dot_n) * (is_floor ? 0.048 : 0.040) * detail_fade;

	vec2 p_pom = p2;
	if (detail_fade > 0.05) {
		float layer_step = 0.20;
		float cur_depth = 0.0;
		vec2 d_uv = pom_dir * layer_step;
		vec2 cur_p = p2;
		float cur_h = eval_relief_height(cur_p, tile_size, is_floor);
		for (int i = 0; i < 5; i++) {
			if (cur_depth >= (1.0 - cur_h)) {
				break;
			}
			cur_p -= d_uv;
			cur_h = eval_relief_height(cur_p, tile_size, is_floor);
			cur_depth += layer_step;
		}
		p_pom = cur_p;
	}

	// Sample 512px seamless multi-frequency PBR mineral maps
	vec2 uv_fine = p_pom * 0.34;
	vec2 uv_micro = p_pom * 1.20;
	vec3 n_map1 = texture(micro_normal_tex, uv_fine).rgb * 2.0 - 1.0;
	vec3 n_map2 = texture(micro_normal_tex, uv_micro).rgb * 2.0 - 1.0;
	vec2 micro_n_xy = (n_map1.xy * 0.68 + n_map2.xy * 0.48) * (is_floor ? 0.44 : 0.60);

	float h_fine = texture(micro_height_tex, uv_fine).r;
	float h_micro = texture(micro_height_tex, uv_micro).r;
	float vein_val = texture(mineral_vein_tex, p_pom * 0.14).r;
	float micro_grain = (h_micro - 0.5) * 0.065;

	// Architectural slabs & recessed mortar joints
	vec2 tc = p_pom / tile_size;
	if (!is_floor) {
		tc.x += floor(tc.y) * 0.5;
	}
	vec2 cell = floor(tc);
	vec2 f = fract(tc);
	vec2 de = min(f, 1.0 - f) * tile_size;
	float seam_d = min(de.x, de.y);
	float aa = max(fwidth(seam_d), 0.0035);
	float groove = 1.0 - smoothstep(0.007, 0.022 + aa, seam_d);
	vec2 seam_dir = de.x < de.y
		? vec2(f.x < 0.5 ? -1.0 : 1.0, 0.0)
		: vec2(0.0, f.y < 0.5 ? -1.0 : 1.0);
	float seam_slope = (1.0 - smoothstep(0.010, 0.056 + aa, seam_d)) * (1.0 - groove);
	float block_var = mix(0.90, 1.08, hash21(cell));
	float chipped_edge = edge_mask * smoothstep(0.60, 0.88, h_fine) * 0.48;

	// Clean, sparse, joint-anchored brittle hairline fractures
	float crack_core = 0.0;
	float branch_crack = 0.0;
	float fissure = 0.0;
	float crack_hf = 1.0;

	if (crack_density > 0.01) {
		vec2 local_m = f * tile_size;
		float r0 = hash21(cell + vec2(11.3, 4.7));
		float r1 = hash21(cell + vec2(27.9, 13.1));
		float r2 = hash21(cell + vec2(5.1, 31.7));
		float r3 = hash21(cell + vec2(43.2, 9.4));

		float threshold = 1.0 - clamp(crack_density, 0.0, 0.85);
		float min_d = 9.0;
		float tip_taper = 1.0;
		if (r0 > threshold) {
			vec2 pA;
			vec2 pB;
			if (r1 < 0.28) {
				pA = vec2(0.0, mix(0.24, 0.80, r2) * tile_size.y);
				pB = vec2(mix(0.32, 0.90, r3) * tile_size.x, r2 > 0.5 ? tile_size.y : 0.0);
			} else if (r1 < 0.56) {
				pA = vec2(mix(0.20, 0.80, r2) * tile_size.x, 0.0);
				pB = vec2(tile_size.x, mix(0.25, 0.82, r3) * tile_size.y);
			} else if (r1 < 0.78) {
				float cx = r2 > 0.5 ? 0.0 : tile_size.x;
				float cy = r3 > 0.5 ? 0.0 : tile_size.y;
				pA = vec2(cx, abs(cy - mix(0.28, 0.62, r2) * tile_size.y));
				pB = vec2(abs(cx - mix(0.28, 0.62, r3) * tile_size.x), cy);
			} else {
				pA = vec2(mix(0.22, 0.78, r2) * tile_size.x, r3 > 0.5 ? 0.0 : tile_size.y);
				pB = vec2(mix(0.28, 0.72, r3) * tile_size.x, mix(0.38, 0.68, r2) * tile_size.y);
			}
			float jag = is_floor ? 0.19 : 0.15;
			vec2 seg1 = brittle_crack_seg(local_m, pA, pB, r0 * 53.0 + r1 * 17.0, jag);
			tip_taper = (r1 >= 0.78) ? (1.0 - smoothstep(0.50, 1.0, seg1.y)) : (0.72 + 0.28 * abs(seg1.y * 2.0 - 1.0));
			min_d = seg1.x;

			float fork_gate = mix(threshold, 1.0, 0.60);
			if (r0 > fork_gate) {
				vec2 fork_start = mix(pA, pB, mix(0.35, 0.62, r2));
				vec2 main_dir = normalize(pB - pA);
				float sgn = r3 > 0.5 ? 1.0 : -1.0;
				vec2 fork_dir = normalize(main_dir * 0.68 + vec2(-main_dir.y, main_dir.x) * (0.73 * sgn));
				vec2 fork_end = clamp(fork_start + fork_dir * mix(0.42, 0.95, r1), vec2(0.0), tile_size);
				vec2 seg2 = brittle_crack_seg(local_m, fork_start, fork_end, r2 * 71.0 + 3.7, 0.11);
				float aa_b = max(fwidth(seg2.x), 0.002);
				float b_w = mix(0.0065, 0.0018, seg2.y);
				branch_crack = 1.0 - smoothstep(b_w * 0.35, b_w + aa_b, seg2.x);
				min_d = min(min_d, seg2.x * 1.15);
			}
		}
		float aa_c = max(fwidth(min_d), 0.002);
		float w_core = mix(0.0022, 0.0085, tip_taper);
		crack_core = 1.0 - smoothstep(w_core * 0.35, w_core + aa_c, min_d);
		fissure = clamp(max(crack_core, branch_crack * 0.82), 0.0, 1.0);
		crack_hf = smoothstep(0.0, 0.022, min_d);
	}

	// View-dependent micro-crystal mineral flecks
	vec2 fleck_cell = floor(p_pom * 36.0);
	float fleck_seed = hash21(fleck_cell);
	vec3 fleck_n = normalize(nw + (vec3(hash21(fleck_cell + 1.7), hash21(fleck_cell + 9.3), hash21(fleck_cell + 5.1)) - 0.5) * 0.9);
	float sparkle_spec = pow(max(dot(reflect(-v_world, fleck_n), normalize(sun_direction)), 0.0), 42.0);
	float sparkle = step(0.87, fleck_seed) * sparkle_spec * detail_fade;

	// Architectural floor obsidian runners & geometric arena metal inlays
	float court_obsidian = 0.0;
	float court_metal = 0.0;
	if (is_floor && court_inlay_enabled) {
		court_obsidian = max(
			1.0 - smoothstep(0.07, 0.13, abs(abs(v_world_pos.x) - 4.8)),
			(1.0 - smoothstep(0.05, 0.09, abs(v_world_pos.x))) * 0.95
		);
		float r_center = length(v_world_pos.xz - vec2(0.0, -2.5));
		float court_ring = clamp(
			(1.0 - smoothstep(0.020, 0.044, abs(r_center - 5.62)))
			+ (1.0 - smoothstep(0.020, 0.044, abs(r_center - 8.50))) * 0.85,
			0.0, 1.0
		);
		court_metal = clamp(
			(1.0 - smoothstep(0.012, 0.028, abs(abs(v_world_pos.x) - 5.02)))
			+ (1.0 - smoothstep(0.012, 0.026, abs(abs(v_world_pos.x) - 4.58))) * 0.7
			+ court_ring,
			0.0, 1.0
		);
	}

	// Preserve authored tonal contrast (limestone/slate/basalt) cleanly without blowing out AgX
	float v_lum = dot(v_vert_color, vec3(0.2126, 0.7152, 0.0722));
	float v_tone = clamp(v_lum / 0.44, 0.62, 1.12);
	float tone_mul = use_vertex_tint ? mix(1.0, v_tone, vertex_tint_strength) : 1.0;

	float height_grad_y = smoothstep(-1.5, 16.0, v_world_pos.y);
	float vein_band = smoothstep(0.26, 0.78, vein_val);
	vec3 stone_body = stone_albedo.rgb * tone_mul * block_var * mix(0.91, 1.06, vein_band) * (1.0 + micro_grain);

	// === Physical Tidal Waterline Wetness & Vertical Rain-Erosion Runoff ===
	float h_above_water = v_world_pos.y - water_level;
	float wave_lap = (vnoise(v_world_pos.xz * 1.15 + vec2(0.0, v_world_pos.y * 0.5)) - 0.5) * 0.22
		+ (h_fine - 0.5) * 0.14;
	float tidal_soak = (1.0 - smoothstep(-0.08, wet_band_height, h_above_water + wave_lap)) * wetness;
	float meniscus = exp(-pow((h_above_water + wave_lap * 0.40) * 5.2, 2.0)) * wetness;

	// Vertical rain-runoff streaks on vertical/steep faces (confined below 5.5m, subtle damp matte patina)
	float vert_face = 1.0 - smoothstep(0.55, 0.90, abs_n.y);
	float not_underside = smoothstep(-0.35, 0.05, nw.y);
	vec2 streak_coord = vec2((abs_n.x > abs_n.z ? v_world_pos.z : v_world_pos.x), v_world_pos.y);
	float s1 = vnoise(vec2(streak_coord.x * 3.8, streak_coord.y * 0.28));
	float s2 = vnoise(vec2(streak_coord.x * 11.5 + 7.1, streak_coord.y * 0.55));
	float runoff_raw = smoothstep(0.52, 0.86, s1 * 0.65 + s2 * 0.35);
	float runoff_height = smoothstep(5.8, 0.35, h_above_water) * smoothstep(-0.08, 0.25, h_above_water);
	float rain_streak = runoff_raw * runoff_height * vert_face * not_underside * rain_streak_strength * wetness;
	// Horizontal top surfaces collect only mild damp darkening (keep matte stone character)
	float top_damp = smoothstep(0.72, 0.94, nw.y) * smoothstep(0.48, 0.84, h_fine) * 0.18 * wetness;

	float total_wet = clamp(max(tidal_soak, max(rain_streak * 0.45, top_damp)), 0.0, 1.0);

	// Subtle, fine-grain shallow-water caustic shimmer strictly hugging the meniscus
	float caustic_band = smoothstep(-0.32, 0.01, h_above_water) * (1.0 - smoothstep(0.03, 0.36, h_above_water));
	float caustic_pat = eval_caustic(v_world_pos.xz + vec2(v_world_pos.y * 0.45), TIME) * caustic_band * wetness * caustic_strength;

	vec3 albedo;
	float roughness;
	float metallic;
	float specular;
	float clearcoat;
	float clearcoat_rough = 0.07;
	float ao;
	vec3 emission;

	if (is_floor) {
		float worn_polish = smoothstep(0.28, 0.72, vein_val * 0.6 + h_fine * 0.4);
		albedo = stone_body;
		albedo = mix(albedo, dark_albedo.rgb, court_obsidian);
		albedo = mix(albedo, inlay_metal.rgb, court_metal);
		albedo *= (1.0 - groove * 0.48);
		albedo = mix(albedo, dark_albedo.rgb * 0.45, fissure * 0.92);

		roughness = mix(dry_roughness * 0.92, 0.54, worn_polish);
		roughness = mix(roughness, 0.18, court_obsidian);
		roughness = mix(roughness, 0.30, court_metal);
		roughness = mix(roughness, 0.92, clamp(groove + fissure, 0.0, 1.0));
		metallic = clamp(court_metal * 0.88 + court_obsidian * 0.10, 0.0, 1.0);
		specular = mix(0.32, 0.62, court_obsidian);
		clearcoat = court_obsidian * 0.35 * (1.0 - groove);
		ao = 1.0 - clamp(groove * 0.50 + fissure * 0.56, 0.0, 0.82);
		emission = crystal_glint_color.rgb * sparkle * (0.12 + court_obsidian * 0.28)
			+ inlay_metal.rgb * court_metal * inlay_emission_strength;
	} else {
		vec3 alt_grad = mix(vec3(0.84, 0.88, 0.93), vec3(1.04, 1.02, 0.99), height_grad_y);
		albedo = stone_body * alt_grad;
		albedo *= mix(1.0, 0.93, panel_recess * 0.55);
		albedo = mix(albedo, dark_albedo.rgb * 1.05, panel_frame_groove * 0.72);
		albedo = mix(albedo, inlay_metal.rgb * 0.96, panel_fillet * 0.88);
		albedo = mix(albedo, dark_albedo.rgb * 1.05, groove * 0.58);
		albedo = mix(albedo, albedo * 1.07, edge_mask * (1.0 - chipped_edge) * 0.32);
		albedo = mix(albedo, dark_albedo.rgb * 0.42, fissure * 0.92);

		// Heavy matte chiseled stone above the tidal band (no silvery foil sheen at grazing angles)
		roughness = mix(dry_roughness * 0.88, min(dry_roughness + 0.06, 0.94), 1.0 - vein_band * 0.50 - h_fine * 0.50);
		roughness = mix(roughness, 0.32, panel_fillet * 0.85);
		roughness = mix(roughness, 0.64, edge_mask * (1.0 - chipped_edge) * 0.35);
		roughness = mix(roughness, 0.94, clamp(groove + panel_frame_groove + fissure, 0.0, 1.0));
		metallic = panel_fillet * 0.86;
		specular = mix(0.28, 0.48, panel_fillet);
		clearcoat = 0.0;
		ao = 1.0 - clamp(groove * 0.50 + panel_frame_groove * 0.52 + fissure * 0.56, 0.0, 0.82);
		emission = crystal_glint_color.rgb * sparkle * 0.08
			+ inlay_metal.rgb * panel_fillet * inlay_emission_strength;
	}

	// Physical wet-basalt transformation strictly hugging the tidal waterline; rain streaks stay damp matte
	vec3 wet_stone_col = mix(albedo * 0.36, dark_albedo.rgb * 0.90, 0.56) * mix(vec3(1.0), wet_tint.rgb * 1.45, 0.26);
	albedo = mix(albedo, wet_stone_col, clamp(tidal_soak * 0.94 + rain_streak * 0.32 + top_damp * 0.22, 0.0, 0.95));
	// Thin dark mineral tide ring right at the meniscus
	albedo *= (1.0 - meniscus * 0.28);
	// Glossy low roughness ONLY inside the tidal waterline band; damp rain streaks stay >= 0.56 matte-damp
	float target_wet_r = mix(wet_roughness, 0.28, clamp(groove * 0.5 + fissure * 0.6, 0.0, 1.0));
	roughness = mix(roughness, 0.56, rain_streak * 0.55);
	roughness = mix(roughness, target_wet_r, clamp(tidal_soak * 0.94 + top_damp * 0.20, 0.0, 0.95));
	specular = mix(specular, 0.58, tidal_soak * 0.80);
	clearcoat = max(clearcoat, clamp(tidal_soak * 0.38 + meniscus * 0.12, 0.0, 0.44) * not_underside * (1.0 - groove * 0.6));
	clearcoat_rough = mix(0.16, 0.10, tidal_soak);

	// Downward-facing bridge/arch undersides stay firmly matte dark stone (never catch bright sky glare)
	float underside = 1.0 - not_underside;
	roughness = mix(roughness, 0.92, underside * 0.85);
	specular = mix(specular, 0.18, underside * 0.85);
	albedo *= mix(1.0, 0.78, underside);

	// Subtle caustics on wet stone near the water surface
	emission += caustic_color.rgb * caustic_pat * (0.35 + 0.45 * (1.0 - groove));

	vec3 crack_grad_w = dFdx(crack_hf) * dpdx + dFdy(crack_hf) * dpdy;
	vec3 crack_tilt = clamp(crack_grad_w * 36.0, vec3(-0.32), vec3(0.32));
	bevel_tilt *= mix(1.0, 0.55 + h_fine * 0.75, chipped_edge);
	// Wet water film slightly smooths ultra-fine micro-roughness normals while preserving masonry seams
	float wet_n_damp = mix(1.0, 0.62, tidal_soak);

	vec3 surf_tilt = (t_axis * (micro_n_xy.x * wet_n_damp + seam_dir.x * seam_slope * 0.48)
		+ b_axis * (micro_n_xy.y * wet_n_damp + seam_dir.y * seam_slope * 0.48)
		+ frame_tilt - crack_tilt) * detail_fade;

	vec3 final_nw = normalize(nw + bevel_tilt + surf_tilt);
	if (dot(final_nw, nw) < 0.22) {
		final_nw = normalize(mix(nw, final_nw, 0.5));
	}
	vec3 view_n = normalize((VIEW_MATRIX * vec4(final_nw, 0.0)).xyz);
	NORMAL = view_n;

	float ndv = clamp(dot(view_n, VIEW), 0.0, 1.0);
	float graz = pow(1.0 - ndv, 4.2);
	emission += crystal_glint_color.rgb * graz * not_underside * (edge_mask * 0.012 + tidal_soak * 0.022);

	ALBEDO = albedo;
	ROUGHNESS = clamp(roughness, 0.09, 0.96);
	METALLIC = clamp(metallic, 0.0, 1.0);
	SPECULAR = specular;
	CLEARCOAT = clamp(clearcoat, 0.0, 1.0);
	CLEARCOAT_ROUGHNESS = clearcoat_rough;
	AO = clamp(ao, 0.16, 1.0);
	AO_LIGHT_AFFECT = 0.64;
	EMISSION = emission;
}
