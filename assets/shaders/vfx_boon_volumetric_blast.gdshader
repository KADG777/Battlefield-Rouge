shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Volumetric Energy Burst & Shock-Shell Shader (Round 2 Refined)
// High-turbulence organic erosion eliminates any smooth spherical bubble silhouette,
// with AgX-calibrated jewel contrast in Preset B-B.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.32, 0.08, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.86, 0.48, 1.0);
uniform float refraction_strength : hint_range(0.0, 0.06) = 0.022;
uniform float intensity : hint_range(0.0, 4.0) = 1.4;
uniform float alpha_scale : hint_range(0.0, 1.5) = 1.0;

varying vec3 local_dir;

void vertex() {
	local_dir = normalize(VERTEX + vec3(1e-5));
	float n1 = vfx_fbm3(local_dir.xy * 3.2 + local_dir.zy * 2.8 + vec2(TIME * 2.0 + time_offset));
	float n2 = vfx_vnoise(local_dir.xz * 6.5 - vec2(TIME * 2.8));
	// Strong irregular turbulent displacement breaks up the geometric sphere silhouette!
	VERTEX += NORMAL * ((n1 - 0.48) * 0.32 + (n2 - 0.5) * 0.14) * (0.55 + 0.45 * progress);
}

void fragment() {
	float t = TIME * 2.2 + time_offset;
	vec2 n_uv = local_dir.xz * 3.6 + vec2(local_dir.y * 2.8, -t * 0.85);
	float n1 = vfx_fbm4(n_uv);
	float n2 = vfx_fbm3(n_uv * 2.2 + vec2(t * 0.6, 3.1));
	vec2 caust = vfx_voronoi_caustics(n_uv * 1.5, t * 1.2);

	float fres = vfx_fresnel(NORMAL, VIEW, mix(2.4, 1.9, style_mode));
	float life = smoothstep(1.0, 0.22, progress);

	// Aggressive lacy erosion so the blast tears into fiery/crystalline plasma wisps, never a clean soap bubble!
	float erosion_cut = mix(0.36, 0.86, pow(progress, 1.05));
	float shell_field = fres * 0.48 + n1 * 0.46 + caust.x * 0.36 + (n2 - 0.5) * 0.18;
	float mask = smoothstep(erosion_cut - 0.11, erosion_cut + 0.14, shell_field);
	if (mask * life < 0.02) {
		discard;
	}

	vec2 refract_off = (vec2(n1 - 0.5, n2 - 0.5) + NORMAL.xy * 0.28)
		* refraction_strength * mix(1.0, 1.35, style_mode) * life;
	vec3 bg = vfx_refract_screen(screen_tex, SCREEN_UV, refract_off, mix(0.06, 0.38, style_mode));

	float burn_edge = smoothstep(erosion_cut + 0.15, erosion_cut, shell_field) * mask;

	// B-A: Dark obsidian-smoke shadow core + incandescent plasma veins + crisp hot rim.
	vec3 ba_col = mix(bg * 0.72, core_color.rgb * 0.65, clamp(fres * 0.65 + n1 * 0.32, 0.0, 0.86))
		+ core_color.rgb * (fres * 1.15 + caust.x * 0.68)
		+ hot_color.rgb * (burn_edge * 1.35 + pow(fres, 2.5) * 0.85);

	// B-B: Rich saturated jewel prism burst anchored by dark void contrast (AgX-safe).
	vec3 prism = vfx_prism_spectrum(fres * 1.1 + n1 * 0.95 - t * 0.38);
	vec3 bb_col = mix(bg * 0.55, mix(core_color.rgb, prism, 0.45) * 0.52, clamp(fres * 0.70 + n1 * 0.28, 0.0, 0.88))
		+ mix(core_color.rgb, prism, 0.52) * (fres * 1.30 + caust.x * 0.92)
		+ mix(hot_color.rgb, prism, 0.35) * (burn_edge * 1.45);

	ALBEDO = mix(ba_col, bb_col, style_mode) * intensity;
	float rim_alpha = 0.08 + 0.64 * pow(fres, 1.35) + burn_edge * 0.24;
	ALPHA = clamp(mask * life * rim_alpha * alpha_scale, 0.0, 0.66);
}
