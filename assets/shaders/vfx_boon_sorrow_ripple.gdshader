shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Sorrow Dash & Tear-Burst Ground Fluid Ripple Shader (Round 2 Refined)
// Pure Cartesian-warped polar ripple waves (zero radial starburst artifacts),
// deep pelagic obsidian trough contrast, dual-pass Voronoi caustics,
// screen-space stone micro-refraction, foam crest erosion, and depth soft fade.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform vec4 deep_color : source_color = vec4(0.012, 0.11, 0.24, 1.0);
uniform vec4 crest_color : source_color = vec4(0.18, 0.76, 1.0, 1.0);
uniform vec4 foam_color : source_color = vec4(0.84, 0.96, 1.0, 1.0);
uniform float refraction_strength : hint_range(0.0, 0.08) = 0.024;
uniform float intensity : hint_range(0.0, 3.0) = 1.0;
uniform float alpha_scale : hint_range(0.0, 1.5) = 1.0;

void fragment() {
	float t = TIME * 1.25 + time_offset;
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r >= 0.86) {
		discard;
	}
	float edge_kill = pow(smoothstep(0.86, 0.56, r), 1.65);

	vec2 dir = r > 1e-4 ? (p / r) : vec2(1.0, 0.0);
	// C-infinity smooth radial advection vector (zero starburst singularity at r -> 0!).
	vec2 smooth_dir = p / max(r, 0.36);
	float ang = atan(dir.y, dir.x);

	// Pure Cartesian fluid turbulence with smooth radial flow.
	vec2 cart_uv = p * 3.2 - smooth_dir * (progress * 1.15 + t * 0.26);
	float n_warp = vfx_fbm4(cart_uv);
	float n_fine = vfx_fbm3(p * 6.2 - smooth_dir * (progress * 1.65 + t * 0.42) + vec2(n_warp * 0.95));
	float r_warped = r + (n_warp - 0.5) * mix(0.085, 0.105, style_mode) * smoothstep(0.06, 0.45, r);

	// Dual-frequency dispersive ripple fronts + dark pelagic trough behind the crest.
	float head_r = mix(0.12, 0.68, pow(progress, 0.72));
	float trail_r = mix(0.05, 0.50, pow(progress, 0.88));
	float sub_r = mix(0.02, 0.35, pow(progress, 1.04));

	float head_band = exp(-pow((r_warped - head_r) / mix(0.044, 0.052, style_mode), 2.0));
	float trough_band = exp(-pow((r_warped - (head_r - 0.072)) / 0.058, 2.0));
	float trail_band = exp(-pow((r_warped - trail_r) / 0.068, 2.0)) * 0.56;
	float sub_band = exp(-pow((r_warped - sub_r) / 0.082, 2.0)) * 0.28;

	// Interior wet sheet behind the wave front.
	float wet_sheet = smoothstep(head_r + 0.05, head_r - 0.14, r_warped) * smoothstep(0.0, 0.08, r);
	float life_fade = smoothstep(1.0, 0.56, progress) * smoothstep(0.0, 0.05, progress);

	// Dual Voronoi caustic web in smooth Cartesian fluid space (crisp organic liquid light net!).
	vec2 caust_uv = p * 4.8 - smooth_dir * (progress * 1.35 + t * 0.36);
	vec2 caust1 = vfx_voronoi_caustics(caust_uv, t * 1.35);
	vec2 caust2 = vfx_voronoi_caustics(caust_uv * 1.55 + vec2(3.1, -2.4), -t * 1.05);
	float caustic_web = pow(clamp(caust1.x * 0.74 + caust2.x * 0.48, 0.0, 1.0), 1.35);

	// Lacy foam crest erosion: cohesive on leading wave lip, breaking into delicate droplets behind.
	float foam_erosion = smoothstep(0.30 + progress * 0.36, 0.74 + progress * 0.18, n_fine * 0.72 + n_warp * 0.44);
	float crest_foam = head_band * (0.42 + 0.82 * foam_erosion) + trail_band * foam_erosion * 0.48;

	// B-B arcane concentric rune-wave arc (crisp jewel contrast, AgX-safe).
	float rune_ring = 0.0;
	if (style_mode > 0.01) {
		float ticks = smoothstep(0.64, 0.90, sin(ang * 24.0 + t * 2.2) * 0.5 + 0.5);
		float arc_line = exp(-pow((r_warped - head_r * 0.83) / 0.014, 2.0));
		float outer_halo = exp(-pow((r_warped - head_r * 1.03) / 0.018, 2.0));
		rune_ring = (arc_line * (0.40 + 0.60 * ticks) + outer_halo * 0.72) * style_mode;
	}

	// Screen-space micro-refraction bending the carved stone floor beneath the wave crest.
	// Strictly gated by edge_kill so refraction reaches 0.0 before r = 0.86 (zero quad clipping!).
	float wave_slope = (head_band * 1.35 + trail_band * 0.65 + caustic_web * 0.30 * wet_sheet);
	vec2 refract_vec = (dir * wave_slope + vec2(n_fine - 0.5, n_warp - 0.5) * 0.42)
		* refraction_strength * mix(1.0, 1.35, style_mode) * life_fade * edge_kill;
	vec3 refracted_bg = vfx_refract_screen(screen_tex, SCREEN_UV, refract_vec, mix(0.06, 0.38, style_mode));

	// Depth-buffer soft edge fade.
	float scene_depth_raw = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, scene_depth_raw);
	vec4 view_scene = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float scene_z = -view_scene.z / max(view_scene.w, 1e-5);
	float frag_z = -VERTEX.z;
	float depth_soft = clamp((scene_z - frag_z) * 2.2 + 0.38, 0.0, 1.0);

	float fres = vfx_fresnel(NORMAL, VIEW, 2.5);

	// B-A: Physical pelagic fluid — deep obsidian water trough + refracted stone + silver-cyan caustics.
	vec3 absorption = mix(refracted_bg, refracted_bg * vec3(0.34, 0.66, 0.86) + deep_color.rgb * 0.72,
		clamp(wet_sheet * 0.48 + trough_band * 0.52 + head_band * 0.35, 0.0, 0.88));
	vec3 ba_col = absorption
		+ crest_color.rgb * (caustic_web * wet_sheet * 0.76 + trail_band * 0.52 + sub_band * 0.24)
		+ mix(crest_color.rgb, foam_color.rgb, 0.58) * (crest_foam * (0.95 + fres * 0.45));

	// B-B: High-contrast Mind-Prism Surge — deep obsidian-indigo shadow trough + jewel prism edge + luminous runes.
	vec3 prism_tint = vfx_prism_spectrum(r * 1.35 - progress * 0.75 + ang * 0.159);
	vec3 bb_crest = mix(crest_color.rgb, prism_tint, 0.55);
	vec3 bb_trough = mix(refracted_bg * vec3(0.24, 0.34, 0.62), deep_color.rgb * 0.95 + vec3(0.03, 0.01, 0.09),
		clamp(wet_sheet * 0.55 + trough_band * 0.62, 0.0, 0.88));
	vec3 bb_col = bb_trough
		+ bb_crest * (caustic_web * wet_sheet * 0.92 + trail_band * 0.75 + head_band * 0.95)
		+ mix(crest_color.rgb, prism_tint, 0.45) * (rune_ring * 1.15)
		+ foam_color.rgb * (crest_foam * 0.82);

	vec3 final_col = mix(ba_col, bb_col, style_mode) * intensity;

	float base_alpha = clamp(
		wet_sheet * mix(0.14, 0.20, style_mode)
		+ trough_band * 0.14
		+ caustic_web * wet_sheet * 0.26
		+ head_band * 0.62
		+ trail_band * 0.34
		+ sub_band * 0.16
		+ crest_foam * 0.46
		+ rune_ring * 0.60,
		0.0, 0.72
	);

	ALBEDO = final_col;
	ALPHA = clamp(base_alpha * life_fade * edge_kill * depth_soft * alpha_scale, 0.0, 0.78);
}
