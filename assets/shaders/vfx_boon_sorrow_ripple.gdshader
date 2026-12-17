shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Sorrow Dash, Tear-Burst & Blast Ground Etched Ripple Shader (Hades II Ink Base)
// Pure Cartesian-warped polar ripple waves (zero radial starburst artifacts),
// deep pelagic obsidian ink trough anchor, sharp etched outer runic crest with
// thermal HDR highlight, Reverse-Z vfx_depth_soft() + vfx_intersection_rim().

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform vec4 deep_color : source_color = vec4(0.008, 0.045, 0.11, 1.0);
uniform vec4 crest_color : source_color = vec4(0.18, 0.76, 1.0, 1.0);
uniform vec4 foam_color : source_color = vec4(0.92, 0.98, 1.0, 1.0);
uniform float refraction_strength : hint_range(0.0, 0.08) = 0.020;
uniform float intensity : hint_range(0.0, 3.0) = 1.05;
uniform float alpha_scale : hint_range(0.0, 1.5) = 1.0;
uniform float soft_distance : hint_range(0.0, 1.5) = 0.045;
uniform float intersection_width : hint_range(0.0, 1.0) = 0.22;

void fragment() {
	float t = TIME * 1.25 + time_offset;
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r >= 0.86) {
		discard;
	}
	float edge_kill = pow(smoothstep(0.86, 0.56, r), 1.65);

	vec2 dir = r > 1e-4 ? (p / r) : vec2(1.0, 0.0);
	vec2 smooth_dir = p / max(r, 0.36);
	float ang = atan(dir.y, dir.x);

	vec2 cart_uv = p * 3.2 - smooth_dir * (progress * 1.15 + t * 0.26);
	float n_warp = vfx_fbm4(cart_uv);
	float n_fine = vfx_fbm3(p * 6.2 - smooth_dir * (progress * 1.65 + t * 0.42) + vec2(n_warp * 0.95));
	float r_warped = r + (n_warp - 0.5) * mix(0.085, 0.105, style_mode) * smoothstep(0.06, 0.45, r);

	float head_r = mix(0.12, 0.68, pow(progress, 0.72));
	float trail_r = mix(0.05, 0.50, pow(progress, 0.88));
	float sub_r = mix(0.02, 0.35, pow(progress, 1.04));

	float head_band = exp(-pow((r_warped - head_r) / mix(0.036, 0.044, style_mode), 2.0));
	float trough_band = exp(-pow((r_warped - (head_r - 0.068)) / 0.062, 2.0));
	float trail_band = exp(-pow((r_warped - trail_r) / 0.060, 2.0)) * 0.56;
	float sub_band = exp(-pow((r_warped - sub_r) / 0.076, 2.0)) * 0.28;

	float wet_sheet = smoothstep(head_r + 0.04, head_r - 0.16, r_warped) * smoothstep(0.0, 0.08, r);
	float life_fade = smoothstep(1.0, 0.54, progress) * smoothstep(0.0, 0.04, progress);

	vec2 caust_uv = p * 4.8 - smooth_dir * (progress * 1.35 + t * 0.36);
	vec2 caust1 = vfx_voronoi_caustics(caust_uv, t * 1.35);
	vec2 caust2 = vfx_voronoi_caustics(caust_uv * 1.55 + vec2(3.1, -2.4), -t * 1.05);
	float caustic_web = pow(clamp(caust1.x * 0.74 + caust2.x * 0.48, 0.0, 1.0), 1.4);

	float foam_erosion = smoothstep(0.28 + progress * 0.38, 0.72 + progress * 0.18, n_fine * 0.72 + n_warp * 0.44);
	float crest_foam = head_band * (0.48 + 0.82 * foam_erosion) + trail_band * foam_erosion * 0.48;

	// Etched runic outer notches (present crisply in both presets, amplified in B-B).
	float rune_ticks = smoothstep(0.60, 0.90, sin(ang * 24.0 + t * 2.0) * 0.5 + 0.5);
	float etch_arc = exp(-pow((r_warped - head_r * 0.86) / 0.012, 2.0)) * (0.35 + 0.65 * rune_ticks);
	float outer_halo = exp(-pow((r_warped - head_r * 1.03) / 0.016, 2.0)) * style_mode;
	float rune_ring = etch_arc * mix(0.45, 1.0, style_mode) + outer_halo * 0.72;

	float wave_slope = (head_band * 1.25 + trail_band * 0.55 + caustic_web * 0.25 * wet_sheet);
	vec2 refract_vec = (dir * wave_slope + vec2(n_fine - 0.5, n_warp - 0.5) * 0.36)
		* refraction_strength * mix(1.0, 1.35, style_mode) * life_fade * edge_kill;
	vec3 refracted_bg = vfx_refract_screen(screen_tex, SCREEN_UV, refract_vec, mix(0.04, 0.32, style_mode));

	float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, min(soft_distance, 0.035));
	float contact_rim = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, 0.025, 2.2)
		* smoothstep(0.35, 0.72, r);

	float fres = vfx_fresnel(NORMAL, VIEW, 2.6);

	// Hades II deep obsidian-ink trough anchoring the expanding wave onto the floor.
	vec3 ink_trough = mix(deep_color.rgb * 0.35 + vec3(0.004, 0.009, 0.018), refracted_bg * vec3(0.14, 0.22, 0.30), 0.24);
	float crest_heat = clamp(
		head_band * 0.92
		+ crest_foam * 0.65
		+ caustic_web * wet_sheet * 0.52
		+ trail_band * 0.42
		+ rune_ring * 0.72
		+ contact_rim * 0.90,
		0.0, 1.0
	);
	vec3 thermal_wave = vfx_thermal_shift_ramp(
		crest_heat,
		deep_color.rgb * 0.4,
		crest_color.rgb * 0.85,
		mix(crest_color.rgb, foam_color.rgb, 0.38),
		foam_color.rgb,
		mix(2.6, 3.4, style_mode)
	);

	vec3 ba_col = mix(ink_trough, thermal_wave, clamp(crest_heat * 1.08, 0.0, 1.0))
		+ foam_color.rgb * (crest_foam * fres * 0.45 + contact_rim * 0.85);

	vec3 prism_tint = vfx_prism_spectrum(r * 1.35 - progress * 0.75 + ang * 0.159);
	vec3 bb_col = mix(ba_col, ink_trough + mix(thermal_wave, prism_tint * 2.4, 0.42) * clamp(crest_heat * 1.15, 0.0, 1.3), 0.48);

	vec3 final_col = mix(ba_col, bb_col, style_mode) * intensity;

	float base_alpha = clamp(
		wet_sheet * mix(0.24, 0.30, style_mode)
		+ trough_band * 0.36
		+ caustic_web * wet_sheet * 0.26
		+ head_band * 0.68
		+ trail_band * 0.36
		+ sub_band * 0.16
		+ crest_foam * 0.48
		+ rune_ring * 0.62
		+ contact_rim * 0.60,
		0.0, 0.78
	);

	ALBEDO = final_col;
	ALPHA = clamp(base_alpha * life_fade * edge_kill * max(depth_soft, contact_rim * 0.85) * alpha_scale, 0.0, 0.78);
}
