shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Wet Obsidian Water Pool & Dash Trail Puddle Shader
// Organic FBM-warped puddle contour, mirror wet sheen, Voronoi caustics,
// gentle concentric capillary ripples, and screen-space refraction.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float seed_offset = 0.0;
uniform vec4 pool_deep : source_color = vec4(0.012, 0.09, 0.19, 1.0);
uniform vec4 pool_caustic : source_color = vec4(0.18, 0.74, 0.98, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 1.0;
uniform float alpha_scale : hint_range(0.0, 1.5) = 1.0;

void fragment() {
	float t = TIME * 0.95 + seed_offset;
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r >= 0.86) {
		discard;
	}
	float edge_kill = pow(smoothstep(0.86, 0.54, r), 1.65);

	// Organic irregular water puddle edge well inside the oversized carrier quad.
	float edge_noise = vfx_fbm4(p * 3.4 + vec2(seed_offset * 2.3, -seed_offset * 1.7));
	float r_eff = r + (edge_noise - 0.5) * 0.22;
	float puddle_mask = smoothstep(0.76, 0.44, r_eff) * edge_kill;
	if (puddle_mask < 0.008) {
		discard;
	}

	// Capillary concentric ripples + animated Voronoi caustic net.
	float capillary = sin(r_eff * 24.0 - t * 3.6 + edge_noise * 4.0) * 0.5 + 0.5;
	capillary = pow(capillary, 3.0) * smoothstep(0.72, 0.20, r_eff);
	vec2 c1 = vfx_voronoi_caustics(p * 4.8 + vec2(t * 0.22, -t * 0.18), t * 1.1);
	vec2 c2 = vfx_voronoi_caustics(p * 7.8 - vec2(t * 0.16, t * 0.24), -t * 0.9);
	float caust = clamp(c1.x * 0.72 + c2.x * 0.45, 0.0, 1.0);

	// Wet rim meniscus sheen kept strictly inside r_eff < 0.74.
	float rim_ring = smoothstep(0.46, 0.64, r_eff) * smoothstep(0.76, 0.60, r_eff) * edge_kill;
	float fres = vfx_fresnel(NORMAL, VIEW, 2.6);

	vec2 refract_off = vec2(cos(r * 14.0 - t * 3.0), sin(r * 14.0 - t * 3.0))
		* (0.006 + caust * 0.008) * mix(1.0, 1.40, style_mode) * puddle_mask * edge_kill * fade;
	vec3 bg = vfx_refract_screen(screen_tex, SCREEN_UV, refract_off, mix(0.04, 0.34, style_mode));

	// Darkened wet-stone base + liquid mirror sheen + cyan caustics.
	vec3 wet_stone = bg * vec3(0.46, 0.64, 0.78) + pool_deep.rgb * 0.65;
	vec3 ba_col = wet_stone
		+ pool_caustic.rgb * (caust * 0.48 + capillary * 0.26 + rim_ring * 0.32)
		+ vec3(0.75, 0.93, 1.0) * (fres * 0.34 + rim_ring * 0.22);

	vec3 prism = vfx_prism_spectrum(r * 1.2 + edge_noise * 0.9 - t * 0.25);
	vec3 bb_col = mix(bg * vec3(0.50, 0.66, 0.95), pool_deep.rgb * 1.2, 0.45)
		+ mix(pool_caustic.rgb, prism, 0.46) * (caust * 0.85 + capillary * 0.45 + rim_ring * 0.78)
		+ vec3(0.86, 0.96, 1.0) * (fres * 0.55);

	ALBEDO = mix(ba_col, bb_col, style_mode) * intensity;
	float pool_alpha = puddle_mask * (0.28 + rim_ring * 0.28 + caust * 0.22) * mix(0.88, 1.0, style_mode);
	ALPHA = clamp(pool_alpha * fade * alpha_scale, 0.0, 0.60);
}
