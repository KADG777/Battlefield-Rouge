shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx, shadows_disabled;

#include "res://assets/shaders/vfx_enemy_common.gdshaderinc"

// Reverse-Z Depth-Softened Enemy Shockwave & Ground Telegraph Shader.
// Integrates vfx_depth_soft() + vfx_intersection_rim() so 3D waves ignite a luminous
// energy contact seam against obsidian pillars & floor instead of hard-clipping plastic rings.
// 0 = Radial volcanic/amber ridge + deep fissures (seamless polar 3D ring/fan, tinted by primary/core/dark)
// 1 = Sorrow abyssal obsidian-sapphire water curtain (seamless polar 3D ring)
// 2 = Ground fissure warning disc (planar UV 0..1, tinted by primary/core/dark)
// 3 = SorrowMonolith abyssal vortex/move telegraph (planar UV 0..1)
// 4 = CrystalBurst jagged shattered impact ring (planar UV 0..1, zero wagon spokes)
// 5 = Sloth amber clockwork gravity / bell detonation pulse disc (planar UV 0..1, tinted by primary/core/dark)
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform int wave_mode = 0;
uniform float preset_surge : hint_range(0.0, 1.0) = 0.0;
uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform float wave_radius = 3.0;
uniform float time_offset = 0.0;
uniform vec4 primary_color : source_color = vec4(1.0, 0.16, 0.015, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.78, 0.28, 1.0);
uniform vec4 dark_color : source_color = vec4(0.018, 0.010, 0.009, 1.0);
uniform float soft_distance : hint_range(0.0, 1.5) = 0.22;
uniform float intersection_width : hint_range(0.0, 1.5) = 0.30;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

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

	// 3D vertical waves use full depth soft/rim gated above floor lip so pillar contacts glow sharply
	// without lighting up the flat floor beneath the wave; ground discs use tight 3.5cm floor tolerance.
	float eff_soft = (wave_mode <= 1) ? soft_distance : min(soft_distance, 0.035);
	float eff_rim_w = (wave_mode <= 1) ? intersection_width : 0.025;
	float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, eff_soft);
	float pillar_gate = (wave_mode <= 1) ? smoothstep(0.08, 0.24, v_local.y) : 1.0;
	float contact_rim = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, eff_rim_w, 1.75) * pillar_gate;
	float contact_core = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, eff_rim_w * 0.38, 2.1) * pillar_gate;
	float depth_gate = max(depth_soft, contact_rim * 0.92);

	if (wave_mode == 0) {
		// WRATH / AMBER 3D SHOCKWAVE: charred basalt crust + molten cracks + glowing pillar contact seam
		vec2 seam_uv = v_polar * max(3.6, wave_radius * 1.45) + vec2(UV.y * 2.2 - t * 1.3, -t * 0.65);
		vec2 vor = vfx_voronoi2(seam_uv);
		float ash_n = vfx_fbm2(seam_uv * 1.7 + vec2(t * 0.3, -t * 1.2));

		float fissure = 1.0 - smoothstep(0.018, mix(0.11, 0.17, surge), vor.y);
		float white_hot = 1.0 - smoothstep(0.0, 0.042, vor.y);
		float lead_edge = smoothstep(0.84, 0.94, UV.y) * (1.0 - smoothstep(0.975, 1.0, UV.y));
		float back_erode = smoothstep(0.04 + ash_n * 0.30, 0.42, UV.y);
		float outer_cut = 1.0 - smoothstep(0.96, 1.0, UV.y);

		ALBEDO = mix(dark_color.rgb * 0.48, dark_color.rgb + primary_color.rgb * 0.05, fissure * 0.55);
		ROUGHNESS = mix(0.86, 0.24, fissure);
		METALLIC = 0.18;

		vec3 ridge_primary = primary_color.rgb;
		vec3 ridge_core = core_color.rgb;
		vec3 contact_em = mix(ridge_primary, ridge_core, 0.58) * (contact_rim * 2.4)
			+ vec3(1.0, 0.97, 0.90) * (contact_core * 2.2);
		vec3 lava_em = ridge_primary * (fissure * mix(1.75, 2.55, surge) + lead_edge * mix(2.6, 3.4, surge) + v_crest * 0.22)
			+ ridge_core * (white_hot * mix(2.1, 3.0, surge) + lead_edge * 0.95)
			+ contact_em;
		EMISSION = lava_em * hdr;
		ALPHA = clamp(back_erode * outer_cut * depth_gate * (0.86 + fissure * 0.14 + lead_edge * 0.25 + contact_rim * 0.45), 0.0, 0.98) * opacity;

	} else if (wave_mode == 1) {
		// SORROW CRY WAVE: deep abyssal obsidian-sapphire curtain + caustics + glowing pillar contact seam
		vec2 seam_uv = v_polar * max(4.0, wave_radius * 1.55) + vec2(UV.y * 2.6 - t * 1.8, t * 0.7);
		vec2 vor = vfx_voronoi2(seam_uv);
		float mist_n = vfx_fbm2(seam_uv * 1.8 + vec2(-t * 0.5, t * 1.4));
		float caustic = (1.0 - smoothstep(0.0, 0.16, vor.y)) * (0.55 + 0.45 * mist_n);
		float lead_crest = smoothstep(0.80, 0.93, UV.y) * (1.0 - smoothstep(0.97, 1.0, UV.y));
		float fade_tail = smoothstep(0.06 + mist_n * 0.28, 0.46, UV.y);
		float outer_cut = 1.0 - smoothstep(0.96, 1.0, UV.y);

		vec3 n_view = normalize(NORMAL);
		float ndv = clamp(abs(dot(n_view, normalize(VIEW))), 0.0, 1.0);
		float fres = vfx_fresnel(ndv, 4.0);

		ALBEDO = mix(vec3(0.004, 0.010, 0.028), vec3(0.012, 0.065, 0.18), caustic * 0.55);
		ROUGHNESS = mix(0.24, 0.48, 1.0 - caustic);
		METALLIC = 0.18;
		CLEARCOAT = mix(0.25, 0.60, clamp(caustic * 0.7 + fres * 0.4, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = 0.22;

		vec3 abyss_col = vec3(0.03, 0.34, 0.98);
		vec3 foam_col = vec3(0.32, 0.88, 1.0);
		vec3 contact_em = foam_col * (contact_rim * 2.8)
			+ vec3(0.92, 0.99, 1.0) * (contact_core * 2.6);
		vec3 cry_em = abyss_col * (caustic * mix(1.55, 2.15, surge) + v_crest * 0.18 + lead_crest * mix(2.3, 3.1, surge))
			+ foam_col * (fres * mix(0.42, 0.80, surge) + lead_crest * 1.05 + pow(caustic, 2.2) * 0.65)
			+ contact_em;
		EMISSION = cry_em * hdr;
		ALPHA = clamp(fade_tail * outer_cut * depth_gate * (0.82 + caustic * 0.14 + lead_crest * 0.24 + fres * 0.12 + contact_rim * 0.45), 0.0, 0.96) * opacity;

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

		ALBEDO = dark_color.rgb;
		ROUGHNESS = 0.86;

		vec3 em = primary_color.rgb * (fissures * (1.5 + progress * 2.4) + outer_ring * 2.6 + inner_countdown * 1.9)
			+ core_color.rgb * (pow(fissures, 2.2) * (1.0 + progress * 2.2) + outer_ring * 0.72 + contact_rim * 1.8);
		EMISSION = em * pulse * hdr;
		ALPHA = clamp((scorching * (0.36 + 0.34 * progress) + fissures * 0.74 + outer_ring * 0.94 + inner_countdown * 0.70 + contact_rim * 0.45) * depth_gate, 0.0, 0.98) * opacity;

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
		ROUGHNESS = 0.28;
		METALLIC = 0.22;

		vec3 em = primary_color.rgb * (spiral_arms * 1.35 + caustics * 1.2 + outer_ring * 2.2 + core_rim * 1.5)
			+ core_color.rgb * (outer_ring * 0.95 + spiral_arms * caustics * 1.35 + contact_rim * 1.6);
		EMISSION = em * (1.0 - abyss_core * 0.72) * hdr;
		ALPHA = clamp((
			abyss_core * 0.84 + spiral_arms * smoothstep(0.98, 0.15, r) * 0.52
			+ caustics * 0.36 + outer_ring * 0.92 + core_rim * 0.62
			+ smoothstep(0.96, 0.0, r) * mix(0.18, 0.30, surge)
			+ contact_rim * 0.40
		) * depth_gate, 0.0, 0.96) * opacity;

	} else if (wave_mode == 5) {
		// SLOTH AMBER CLOCKWORK GRAVITY / BELL PULSE DISC (planar UV 0..1, 100% palette-driven)
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		if (r > 1.0) { discard; }
		float ang = atan(p.y, p.x);

		float ease_p = 1.0 - pow(1.0 - clamp(progress, 0.0, 1.0), 2.2);
		float crest_r = clamp(0.10 + ease_p * 0.85, 0.0, 0.96);
		float crest_w = mix(0.11, 0.045, ease_p) * (0.90 + 0.30 * surge);
		float crest = 1.0 - smoothstep(0.0, crest_w, abs(r - crest_r));

		float echo_r = max(0.04, crest_r - 0.19);
		float echo = (1.0 - smoothstep(0.0, 0.036, abs(r - echo_r))) * smoothstep(0.14, 0.36, crest_r) * 0.62;

		float outer_bezel = smoothstep(0.90, 0.945, r) * (1.0 - smoothstep(0.975, 1.0, r));
		float inner_bezel = (1.0 - smoothstep(0.008, 0.022, abs(r - 0.80))) * 0.55;
		float tick_band = smoothstep(0.81, 0.84, r) * (1.0 - smoothstep(0.92, 0.95, r));
		float dial_ticks = smoothstep(0.86, 0.96, cos(ang * 12.0)) * tick_band;

		vec2 crystal_uv = p * 3.8 + vec2(cos(ang), sin(ang)) * (0.28 - ease_p * 0.35);
		vec2 vor = vfx_voronoi2(crystal_uv);
		float facet_veins = (1.0 - smoothstep(0.015, 0.12, vor.y)) * smoothstep(crest_r + 0.06, max(0.0, crest_r - 0.38), r);

		float core_flash = smoothstep(0.32, 0.0, r) * (1.0 - smoothstep(0.0, 0.45, progress));
		float life_fade = 1.0 - smoothstep(0.32, 1.0, progress);

		ALBEDO = dark_color.rgb;
		ROUGHNESS = 0.48;
		METALLIC = 0.30;

		vec3 em = primary_color.rgb * (crest * mix(2.2, 2.9, surge) + echo * 1.45 + outer_bezel * 1.9 + inner_bezel * 0.95 + dial_ticks * 1.6 + facet_veins * 0.95)
			+ core_color.rgb * (pow(crest, 2.0) * 1.45 + core_flash * 1.85 + outer_bezel * 0.55 + dial_ticks * 0.45 + contact_rim * 1.75);
		EMISSION = em * hdr;
		ALPHA = clamp((crest * 0.90 + echo * 0.52 + outer_bezel * 0.86 + inner_bezel * 0.45 + dial_ticks * 0.68 + facet_veins * 0.34 + core_flash * 0.58 + contact_rim * 0.40) * life_fade * depth_gate, 0.0, 0.95) * opacity;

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
		vec3 em = mix(primary_color.rgb, core_color.rgb, band * 0.58) * (band * 1.95 + crack_web * 0.95 + inner_mist * 0.85)
			+ core_color.rgb * (contact_rim * 1.7);
		EMISSION = em * hdr;
		ALPHA = clamp((band * 0.82 + crack_web * 0.36 + inner_mist * 0.42 + contact_rim * 0.40) * life_fade * depth_gate, 0.0, 0.92) * opacity;
	}
}
