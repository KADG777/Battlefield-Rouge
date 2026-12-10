shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Dual Boon Intertwined Helical Prism Pillar & Runic Caustic Collapse Ring Shader (Round 2 Refined)
// AgX-calibrated jewel contrast: deep obsidian-void anchor + crisp counter-rotating dual helices.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float mode_pillar : hint_range(0.0, 1.0) = 0.0;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform vec4 color_a : source_color = vec4(0.95, 0.24, 0.18, 1.0);
uniform vec4 color_b : source_color = vec4(0.56, 0.28, 0.98, 1.0);
uniform float intensity : hint_range(0.0, 3.5) = 1.2;

void fragment() {
	float t = TIME * 1.85 + time_offset;

	if (mode_pillar > 0.5) {
		float u = UV.x;
		float v = UV.y;
		float a_rad = u * VFX_TAU;
		float fbm_v = vfx_fbm4(vec2(cos(a_rad) * 2.2, sin(a_rad) * 2.2 + v * 3.8 - t * 1.0));

		float helix_a = sin((u * 2.0 + v * 1.45 - t * 0.55) * VFX_TAU + fbm_v * 2.2);
		float helix_b = sin((u * 2.0 - v * 1.45 + t * 0.62 + 0.5) * VFX_TAU - fbm_v * 2.0);
		float strand_a = smoothstep(0.42, 0.94, helix_a);
		float strand_b = smoothstep(0.42, 0.94, helix_b);
		float cross_spark = pow(clamp(strand_a * strand_b * 2.0, 0.0, 1.0), 1.6);

		float v_mask = smoothstep(0.0, 0.14, v) * smoothstep(1.0, 0.24, v);
		float fres = vfx_fresnel(NORMAL, VIEW, 2.0);

		vec2 ref_off = vec2(helix_a - helix_b, fbm_v - 0.5) * 0.016 * mix(1.0, 1.35, style_mode) * v_mask * fade;
		vec3 bg = vfx_refract_screen(screen_tex, SCREEN_UV, ref_off, mix(0.08, 0.40, style_mode));

		vec3 dual_mix = color_a.rgb * strand_a + color_b.rgb * strand_b;
		vec3 prism = vfx_prism_spectrum(u * 2.0 + v * 1.15 - t * 0.42);

		vec3 ba_col = mix(bg * 0.72, dual_mix * 0.75, clamp((strand_a + strand_b) * 0.55, 0.0, 0.88))
			+ dual_mix * (0.72 + fres * 0.68)
			+ vec3(1.0, 0.92, 0.86) * (cross_spark * 1.05);
		vec3 bb_col = mix(bg * 0.52, mix(dual_mix, prism, 0.42) * 0.65, clamp((strand_a + strand_b) * 0.62, 0.0, 0.90))
			+ mix(dual_mix, prism, 0.48) * (1.05 + fres * 0.95)
			+ mix(vec3(1.0, 0.95, 1.0), prism, 0.35) * (cross_spark * 1.35);

		ALBEDO = mix(ba_col, bb_col, style_mode) * intensity;
		float a = clamp((strand_a * 0.66 + strand_b * 0.66 + fres * 0.20) * v_mask * fade, 0.0, 0.90);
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

		float outer_ring = exp(-pow((r - 0.72) / 0.034, 2.0));
		float mid_ring = exp(-pow((r - 0.49) / 0.020, 2.0));
		float runes = smoothstep(0.66, 0.92, sin(ang * 16.0 - t * 1.6) * 0.5 + 0.5) * exp(-pow((r - 0.60) / 0.068, 2.0));
		float swirl_band = smoothstep(0.25, 0.88, sin(ang * 2.0 + r * 7.5 - t * 2.0) * 0.5 + 0.5);

		vec3 dual_col = mix(color_a.rgb, color_b.rgb, clamp(swirl_band * 0.7 + n_swirl * 0.3, 0.0, 1.0));
		vec3 prism = vfx_prism_spectrum(r * 1.4 + ang * 0.159 - t * 0.35);

		vec2 ref_off = (dir * (outer_ring * 0.015) + vec2(n_swirl - 0.5) * 0.011) * mix(1.0, 1.35, style_mode) * fade * edge_kill;
		vec3 bg = vfx_refract_screen(screen_tex, SCREEN_UV, ref_off, mix(0.06, 0.36, style_mode));

		float body_mask = smoothstep(0.84, 0.48, r + (n_swirl - 0.5) * 0.15) * edge_kill;

		vec3 ba_col = mix(bg * vec3(0.45, 0.42, 0.58), dual_col * 0.24, clamp(body_mask * 0.62, 0.0, 0.80))
			+ dual_col * (caust.x * body_mask * 0.78 + outer_ring * 1.05 + mid_ring * 0.78 + runes * 0.72)
			+ vec3(0.95, 0.90, 1.0) * (outer_ring * caust.x * 0.62);

		vec3 bb_col = mix(bg * vec3(0.26, 0.24, 0.46), mix(dual_col, prism, 0.35) * 0.28, clamp(body_mask * 0.66, 0.0, 0.84))
			+ mix(dual_col, prism, 0.48) * (caust.x * body_mask * 1.05 + outer_ring * 1.25 + mid_ring * 0.98 + runes * 1.15)
			+ mix(vec3(0.96, 0.90, 1.0), prism, 0.42) * (outer_ring * 0.55 + runes * 0.45);

		ALBEDO = mix(ba_col, bb_col, style_mode) * intensity;
		float a = clamp((body_mask * 0.46 + caust.x * body_mask * 0.40 + outer_ring * 0.84 + mid_ring * 0.62 + runes * 0.62) * fade * edge_kill, 0.0, 0.94);
		ALPHA = a;
	}
}
