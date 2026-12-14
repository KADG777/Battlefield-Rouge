shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx, shadows_disabled;

#include "res://assets/shaders/vfx_enemy_common.gdshaderinc"

// 0 = Wrath volcanic basalt ridge + deep magma fissures (seamless polar 3D ring/fan)
// 1 = Sorrow abyssal obsidian-sapphire water curtain (seamless polar 3D ring)
// 2 = SpireEruption ground fissure warning disc (planar UV 0..1)
// 3 = SorrowMonolith abyssal vortex/move telegraph (planar UV 0..1)
// 4 = CrystalBurst jagged shattered impact ring (planar UV 0..1, zero wagon spokes)
uniform int wave_mode = 0;
uniform float preset_surge : hint_range(0.0, 1.0) = 0.0;
uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform float wave_radius = 3.0;
uniform float time_offset = 0.0;
uniform vec4 primary_color : source_color = vec4(1.0, 0.16, 0.015, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.78, 0.28, 1.0);
uniform vec4 dark_color : source_color = vec4(0.018, 0.010, 0.009, 1.0);

varying vec3 v_local;
varying vec2 v_polar;
varying float v_crest;

void vertex() {
	float t = TIME + time_offset;
	vec3 p = VERTEX;
	v_crest = 0.0;
	// Seamless polar direction from actual ring geometry (zero wrap seam at UV.x = 0/1)
	float r_xz = max(length(p.xz), 0.0001);
	v_polar = p.xz / r_xz;

	if (wave_mode == 0) {
		float ridge_profile = sin(clamp(UV.y, 0.0, 1.0) * 3.14159265);
		vec2 seam_free = v_polar * 3.2 + vec2(wave_radius * 0.22 - t * 0.7, t * 0.35);
		float jagged = vfx_fbm2(seam_free);
		float crag = pow(jagged, 1.35);
		float crest_h = mix(0.36, 0.74, preset_surge) * ridge_profile * (0.38 + 1.15 * crag);
		p.y += crest_h;
		v_crest = ridge_profile * clamp(crag * 1.25, 0.0, 1.2);
	} else if (wave_mode == 1) {
		float profile = pow(sin(clamp(UV.y, 0.0, 1.0) * 3.14159265), 0.8);
		float a = atan(v_polar.y, v_polar.x);
		float swell = 0.76 + 0.16 * sin(a * 6.0 + t * 4.5)
			+ 0.10 * cos(a * 13.0 - wave_radius * 2.0 + t * 2.2);
		float crest_h = mix(0.52, 0.64, preset_surge) * profile * swell;
		p.y += crest_h;
		v_crest = profile * clamp(swell, 0.0, 1.2);
	}
	VERTEX = p;
	v_local = p;
}

void fragment() {
	float t = TIME + time_offset;
	float surge = preset_surge;
	float hdr = mix(1.0, 1.32, surge);

	if (wave_mode == 0) {
		// WRATH SHOCKWAVE: truly charred volcanic basalt crust torn by deep molten cracks
		// Seamless 3D coordinates prevent any UV wrap seam on full rings.
		vec2 seam_uv = v_polar * max(3.6, wave_radius * 1.45) + vec2(UV.y * 2.2 - t * 1.3, -t * 0.65);
		vec2 vor = vfx_voronoi2(seam_uv);
		float ash_n = vfx_fbm2(seam_uv * 1.7 + vec2(t * 0.3, -t * 1.2));

		float fissure = 1.0 - smoothstep(0.018, mix(0.11, 0.17, surge), vor.y);
		float white_hot = 1.0 - smoothstep(0.0, 0.042, vor.y);
		// Razor-sharp outer molten threat hairline at UV.y = 0.90..0.97 for 0.1s jump readability
		float lead_edge = smoothstep(0.84, 0.94, UV.y) * (1.0 - smoothstep(0.975, 1.0, UV.y));
		float back_erode = smoothstep(0.04 + ash_n * 0.30, 0.42, UV.y);
		float outer_cut = 1.0 - smoothstep(0.96, 1.0, UV.y);

		// Deep dark charred obsidian-basalt body (no salmon washout under AgX!)
		ALBEDO = mix(vec3(0.012, 0.007, 0.006), vec3(0.055, 0.014, 0.008), fissure * 0.55);
		ROUGHNESS = mix(0.84, 0.22, fissure);
		METALLIC = 0.20;

		vec3 deep_magma = vec3(0.98, 0.11, 0.008);
		vec3 molten_gold = vec3(1.0, 0.68, 0.18);
		vec3 lava_em = deep_magma * (fissure * mix(1.75, 2.55, surge) + lead_edge * mix(2.6, 3.4, surge) + v_crest * 0.22)
			+ molten_gold * (white_hot * mix(2.1, 3.0, surge) + lead_edge * 0.85);
		EMISSION = lava_em * hdr;
		ALPHA = clamp(back_erode * outer_cut * (0.86 + fissure * 0.14 + lead_edge * 0.25), 0.0, 0.98);

	} else if (wave_mode == 1) {
		// SORROW CRY WAVE: deep abyssal obsidian-sapphire liquid curtain + electric blue caustics
		vec2 seam_uv = v_polar * max(4.0, wave_radius * 1.55) + vec2(UV.y * 2.6 - t * 1.8, t * 0.7);
		vec2 vor = vfx_voronoi2(seam_uv);
		float mist_n = vfx_fbm2(seam_uv * 1.8 + vec2(-t * 0.5, t * 1.4));
		float caustic = (1.0 - smoothstep(0.0, 0.16, vor.y)) * (0.55 + 0.45 * mist_n);
		float lead_crest = smoothstep(0.80, 0.93, UV.y) * (1.0 - smoothstep(0.97, 1.0, UV.y));
		float fade_tail = smoothstep(0.06 + mist_n * 0.28, 0.46, UV.y);
		float outer_cut = 1.0 - smoothstep(0.96, 1.0, UV.y);

		vec3 n_view = normalize(NORMAL);
		float ndv = clamp(abs(dot(n_view, normalize(VIEW))), 0.0, 1.0);
		float fres = vfx_fresnel(ndv, 4.2);

		// Deep obsidian-abyssal water body so electric-blue caustics & threat edge pop sharply
		ALBEDO = mix(vec3(0.003, 0.012, 0.036), vec3(0.012, 0.08, 0.22), caustic * 0.55);
		ROUGHNESS = 0.08;
		METALLIC = 0.22;
		CLEARCOAT = 1.0;

		vec3 abyss_blue = vec3(0.04, 0.36, 0.96);
		vec3 foam_cyan = vec3(0.45, 0.88, 1.0);
		vec3 cry_em = abyss_blue * (caustic * mix(1.45, 2.05, surge) + v_crest * 0.16 + lead_crest * mix(2.2, 3.0, surge))
			+ foam_cyan * (fres * mix(0.38, 0.75, surge) + lead_crest * 0.90 + pow(caustic, 2.2) * 0.60);
		EMISSION = cry_em * hdr;
		ALPHA = clamp(fade_tail * outer_cut * (0.82 + caustic * 0.14 + lead_crest * 0.22 + fres * 0.12), 0.0, 0.96);

	} else if (wave_mode == 2) {
		// SPIRE ERUPTION GROUND FISSURE WARNING DISC
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		if (r > 1.0) { discard; }
		float ang = atan(p.y, p.x);

		vec2 crack_p = p * 3.8 + vec2(cos(ang), sin(ang)) * 0.25;
		vec2 vor = vfx_voronoi2(crack_p);
		float noise_m = vfx_fbm2(p * 3.6 - vec2(0.0, t * 1.1));
		float crack_w = mix(0.032, 0.125, progress) * (0.85 + 0.32 * surge);
		float fissures = (1.0 - smoothstep(0.012, crack_w, vor.y)) * smoothstep(0.96, 0.15, r);
		float scorching = smoothstep(0.95, 0.28, r) * (0.50 + 0.50 * noise_m);

		float outer_ring = smoothstep(0.89, 0.945, r) * (1.0 - smoothstep(0.97, 1.0, r));
		float inner_countdown = 1.0 - smoothstep(0.016, 0.042, abs(r - (1.0 - progress * 0.84)));
		float pulse = 0.84 + 0.16 * sin(t * (10.0 + progress * 22.0));

		ALBEDO = vec3(0.014, 0.008, 0.007);
		ROUGHNESS = 0.86;

		vec3 em = vec3(0.98, 0.13, 0.012) * (fissures * (1.5 + progress * 2.4) + outer_ring * 2.6 + inner_countdown * 1.9)
			+ vec3(1.0, 0.72, 0.22) * (pow(fissures, 2.2) * (1.0 + progress * 2.2) + outer_ring * 0.72);
		EMISSION = em * pulse * hdr;
		ALPHA = clamp(scorching * (0.36 + 0.34 * progress) + fissures * 0.74 + outer_ring * 0.94 + inner_countdown * 0.70, 0.0, 0.98);

	} else if (wave_mode == 3) {
		// SORROW MONOLITH ABYSSAL VORTEX / MOVE TELEGRAPH
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		if (r > 1.0) { discard; }
		float ang = atan(p.y, p.x);

		float swirl_a = ang + r * 4.8 - t * 2.8;
		vec2 spiral_uv = vec2(cos(swirl_a), sin(swirl_a)) * (r * 3.6) + vec2(t * 0.5, -t * 0.7);
		vec2 vor = vfx_voronoi2(spiral_uv);
		float fbm = vfx_fbm2(spiral_uv * 1.3);

		float spiral_arms = pow(0.5 + 0.5 * sin(ang * 3.0 + r * 9.5 - t * 4.2 + fbm * 2.2), 3.2);
		float caustics = (1.0 - smoothstep(0.0, 0.18, vor.y)) * smoothstep(0.98, 0.12, r);
		float outer_ring = smoothstep(0.90, 0.95, r) * (1.0 - smoothstep(0.975, 1.0, r));
		float abyss_core = smoothstep(0.36, 0.02, r);
		float core_rim = smoothstep(0.24, 0.31, r) * (1.0 - smoothstep(0.32, 0.39, r));

		ALBEDO = mix(vec3(0.005, 0.014, 0.032), vec3(0.001, 0.003, 0.008), abyss_core);
		ROUGHNESS = 0.12;
		METALLIC = 0.25;

		vec3 em = primary_color.rgb * (spiral_arms * 1.35 + caustics * 1.2 + outer_ring * 2.2 + core_rim * 1.5)
			+ core_color.rgb * (outer_ring * 0.95 + spiral_arms * caustics * 1.35);
		EMISSION = em * (1.0 - abyss_core * 0.72) * hdr;
		ALPHA = clamp(
			abyss_core * 0.84 + spiral_arms * smoothstep(0.98, 0.15, r) * 0.52
			+ caustics * 0.36 + outer_ring * 0.92 + core_rim * 0.62
			+ smoothstep(0.96, 0.0, r) * mix(0.18, 0.30, surge),
			0.0, 0.96
		);

	} else {
		// CRYSTAL BURST IMPACT SHOCKWAVE: jagged organic shatter burst (zero wagon-wheel spokes)
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		if (r > 1.0) { discard; }
		vec2 polar = r > 0.001 ? p / r : vec2(1.0, 0.0);
		float jagged = vfx_fbm2(polar * 3.4 + vec2(progress * 1.8, time_offset * 3.1));
		vec2 vor = vfx_voronoi2(p * 4.5 + vec2(time_offset, -progress));
		float crack_web = (1.0 - smoothstep(0.01, 0.14, vor.y)) * smoothstep(0.95, 0.25, r);

		float ring_pos = clamp(0.18 + progress * 0.74, 0.0, 0.92);
		float ring_w = mix(0.14, 0.045, progress) * (0.85 + 0.45 * surge);
		float warped_r = r + (jagged - 0.5) * 0.14;
		float band = 1.0 - smoothstep(0.0, ring_w, abs(warped_r - ring_pos));
		float inner_mist = smoothstep(ring_pos + 0.02, ring_pos - 0.36, warped_r) * jagged * 0.42;
		float life_fade = (1.0 - smoothstep(0.20, 1.0, progress));

		ALBEDO = dark_color.rgb;
		vec3 em = mix(primary_color.rgb, core_color.rgb, band * 0.58) * (band * 1.95 + crack_web * 0.95 + inner_mist * 0.85);
		EMISSION = em * hdr;
		ALPHA = clamp((band * 0.82 + crack_web * 0.36 + inner_mist * 0.42) * life_fade, 0.0, 0.92);
	}
}
