shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Dual Boon Intertwined Helical Prism Pillar & Hades II Dark-Ink Runic Collapse Ring.
// Deep obsidian-void ink core anchors saturated crimson/violet counter-rotating helices,
// with crisp white-hot crossover sparks and Reverse-Z vfx_depth_soft() + vfx_intersection_rim().

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float mode_pillar : hint_range(0.0, 1.0) = 0.0;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform vec4 color_a : source_color = vec4(0.95, 0.24, 0.18, 1.0);
uniform vec4 color_b : source_color = vec4(0.56, 0.28, 0.98, 1.0);
uniform float intensity : hint_range(0.0, 3.5) = 1.2;
uniform float soft_distance : hint_range(0.0, 1.5) = 0.22;
uniform float intersection_width : hint_range(0.0, 1.0) = 0.22;

void fragment() {
	float t = TIME * 1.85 + time_offset;

	if (mode_pillar > 0.5) {
		float u = UV.x;
		float v = UV.y;
		float a_rad = u * VFX_TAU;
		float fbm_v = vfx_fbm4(vec2(cos(a_rad) * 2.2, sin(a_rad) * 2.2 + v * 3.8 - t * 1.0));

		float helix_a = sin((u * 2.0 + v * 1.45 - t * 0.55) * VFX_TAU + fbm_v * 2.2);
		float helix_b = sin((u * 2.0 - v * 1.45 + t * 0.62 + 0.5) * VFX_TAU - fbm_v * 2.0);
		float strand_a = smoothstep(0.46, 0.94, helix_a);
		float strand_b = smoothstep(0.46, 0.94, helix_b);
		float cross_spark = pow(clamp(strand_a * strand_b * 2.6, 0.0, 1.0), 1.7);

		float v_mask = smoothstep(0.0, 0.12, v) * smoothstep(1.0, 0.22, v);
		float fres = vfx_fresnel(NORMAL, VIEW, 2.4);

		float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
		float contact_rim = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, intersection_width, 1.85);

		vec3 ink_core = vec3(0.010, 0.008, 0.020);
		vec3 dual_mix = color_a.rgb * strand_a + color_b.rgb * strand_b;
		vec3 dual_norm = dual_mix / max(strand_a + strand_b, 0.001);
		float energy_heat = clamp((strand_a + strand_b) * 0.42 + cross_spark * 0.85 + contact_rim * 0.65, 0.0, 1.0);
		vec3 thermal = vfx_thermal_shift_ramp(
			energy_heat,
			ink_core,
			dual_norm * 0.92,
			dual_norm * 1.25,
			vec3(1.0, 0.96, 0.92),
			mix(2.2, 2.9, style_mode)
		);

		vec3 prism = vfx_prism_spectrum(u * 2.0 + v * 1.15 - t * 0.42);
		float strand_cov = clamp(strand_a * 0.82 + strand_b * 0.82 + cross_spark + contact_rim * 0.75, 0.0, 1.0);
		vec3 ba_col = mix(ink_core, thermal, strand_cov)
			+ vec3(1.0, 0.96, 0.92) * (cross_spark * 1.45 + contact_rim * 0.95);
		vec3 bb_col = mix(ba_col, mix(ink_core, mix(thermal, prism * 2.2, 0.36), strand_cov) + vec3(1.0, 0.96, 1.0) * (cross_spark * 1.6), 0.46);

		ALBEDO = mix(ba_col, bb_col, style_mode) * intensity;
		float a = clamp((0.36 * (1.0 - fres) + strand_a * 0.68 + strand_b * 0.68 + fres * 0.22 + contact_rim * 0.72) * v_mask * fade * max(depth_soft, contact_rim * 0.85), 0.0, 0.94);
		ALPHA = a;
		if (ALPHA < 0.02) {
			discard;
		}
	} else {
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		if (r >= 0.88) {
			discard;
		}
		float edge_kill = pow(smoothstep(0.88, 0.62, r), 1.55);
		vec2 dir = r > 1e-4 ? (p / r) : vec2(1.0, 0.0);
		float ang = atan(dir.y, dir.x);

		float spiral_a = ang + r * 4.2 - t * 1.15;
		vec2 sp_uv = vec2(cos(spiral_a), sin(spiral_a)) * (r * 3.6) + p * 2.4;
		vec2 caust = vfx_voronoi_caustics(sp_uv, t * 1.1);
		float n_swirl = vfx_fbm4(sp_uv * 0.9 - vec2(t * 0.35));

		float outer_ring = exp(-pow((r - 0.72) / 0.024, 2.0));
		float mid_ring = exp(-pow((r - 0.49) / 0.015, 2.0));
		float runes = smoothstep(0.64, 0.92, sin(ang * 16.0 - t * 1.6) * 0.5 + 0.5) * exp(-pow((r - 0.60) / 0.055, 2.0));
		float swirl_band = smoothstep(0.25, 0.88, sin(ang * 2.0 + r * 7.5 - t * 2.0) * 0.5 + 0.5);

		vec3 dual_col = mix(color_a.rgb, color_b.rgb, clamp(swirl_band * 0.72 + n_swirl * 0.28, 0.0, 1.0));
		vec3 prism = vfx_prism_spectrum(r * 1.4 + ang * 0.159 - t * 0.35);

		float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, min(soft_distance, 0.035));
		float contact_rim = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, 0.025, 2.2)
			* smoothstep(0.45, 0.72, r);

		float body_mask = smoothstep(0.84, 0.46, r + (n_swirl - 0.5) * 0.15) * edge_kill;

		// Deep obsidian-void ink core with vividly saturated crimson/violet runes (zero bleached white wash).
		vec3 ink_anchor = vec3(0.010, 0.007, 0.018);
		float filament = clamp(outer_ring * 0.95 + mid_ring * 0.62 + runes * 0.78 + pow(caust.x, 1.8) * body_mask * 0.45 + contact_rim * 0.85, 0.0, 1.0);
		float hot_crest = clamp(outer_ring * caust.x * 0.90 + runes * outer_ring * 0.85 + contact_rim * 0.80, 0.0, 1.0);
		vec3 thermal_rune = vfx_thermal_shift_ramp(
			clamp(filament * 0.65 + hot_crest * 0.45, 0.0, 1.0),
			ink_anchor,
			dual_col * 0.90,
			dual_col * 1.25,
			vec3(1.0, 0.95, 0.98),
			mix(2.2, 2.8, style_mode)
		);

		vec3 ba_col = mix(ink_anchor, thermal_rune, clamp(filament * 1.05, 0.0, 1.0))
			+ vec3(1.0, 0.94, 0.98) * (hot_crest * 0.95);
		vec3 bb_col = mix(ba_col, ink_anchor + mix(thermal_rune, prism * 2.1, 0.38) * clamp(filament * 1.1, 0.0, 1.3), 0.46);

		ALBEDO = mix(ba_col, bb_col, style_mode) * intensity;
		float a = clamp((body_mask * 0.72 + outer_ring * 0.90 + mid_ring * 0.62 + runes * 0.68 + contact_rim * 0.70) * fade * edge_kill * max(depth_soft, contact_rim * 0.85), 0.0, 0.94);
		ALPHA = a;
		if (ALPHA < 0.01) {
			discard;
		}
	}
}
