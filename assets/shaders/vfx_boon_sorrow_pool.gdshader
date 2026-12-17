shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Hades II Dark Obsidian-Ink Water Pool Shader.
// Anchors solidly to stone floors with a pitch-deep pelagic obsidian ink interior
// (zero pale blue plastic mat, zero floor-wide blowout), delicate submerged sapphire
// caustics, razor-sharp etched outer runic meniscus rim, and Reverse-Z vfx_depth_soft().

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float seed_offset = 0.0;
uniform vec4 pool_deep : source_color = vec4(0.005, 0.020, 0.055, 1.0);
uniform vec4 pool_caustic : source_color = vec4(0.10, 0.68, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 1.0;
uniform float alpha_scale : hint_range(0.0, 1.5) = 1.0;
uniform float soft_distance : hint_range(0.0, 1.5) = 0.032;
uniform float intersection_width : hint_range(0.0, 1.0) = 0.025;

void fragment() {
	float t = TIME * 0.95 + seed_offset;
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r >= 0.88) {
		discard;
	}
	float edge_kill = pow(smoothstep(0.88, 0.60, r), 1.6);
	vec2 dir = r > 1e-4 ? (p / r) : vec2(1.0, 0.0);
	float ang = atan(dir.y, dir.x);

	// Organic ink puddle contour well inside carrier quad.
	float edge_noise = vfx_fbm4(p * 3.4 + vec2(seed_offset * 2.3, -seed_offset * 1.7));
	float r_eff = r + (edge_noise - 0.5) * 0.17;
	float puddle_mask = smoothstep(0.75, 0.52, r_eff) * edge_kill;
	if (puddle_mask < 0.008) {
		discard;
	}

	// Delicate submerged Voronoi caustics + subtle capillary rings inside deep ink.
	float capillary = sin(r_eff * 22.0 - t * 3.2 + edge_noise * 3.5) * 0.5 + 0.5;
	capillary = pow(capillary, 5.0) * smoothstep(0.64, 0.18, r_eff);
	vec2 c1 = vfx_voronoi_caustics(p * 4.8 + vec2(t * 0.22, -t * 0.18), t * 1.1);
	vec2 c2 = vfx_voronoi_caustics(p * 7.8 - vec2(t * 0.16, t * 0.24), -t * 0.9);
	float caust = pow(clamp(c1.x * 0.72 + c2.x * 0.45, 0.0, 1.0), 2.8);

	// Razor-sharp Hades II etched outer runic perimeter (strictly at the pool rim).
	float outer_rim = exp(-pow((r_eff - 0.68) / 0.018, 2.0)) * edge_kill;
	float inner_etch = exp(-pow((r_eff - 0.57) / 0.010, 2.0)) * edge_kill;
	float rune_notch = smoothstep(0.58, 0.92, cos(ang * 18.0 - t * 0.85 + edge_noise * 2.0) * 0.5 + 0.5);
	float etched_rim = outer_rim * (0.68 + 0.48 * rune_notch) + inner_etch * rune_notch * 0.60;

	// Reverse-Z depth softness & tight vertical wall/pillar contact seam (avoids firing on floor below).
	float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float contact_rim = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, intersection_width, 2.2)
		* smoothstep(0.42, 0.66, r_eff);

	// Pitch-deep Hades II obsidian-abyssal ink base (V < 0.04) firmly anchors onto stone floor!
	vec3 ink_base = vec3(0.004, 0.014, 0.036) + pool_deep.rgb * 0.22;

	// Rich sapphire-cyan caustics inside dark ink; crisp HDR cyan-white ONLY on etched outer rim.
	float rim_heat = clamp(etched_rim * 0.95 + contact_rim * 0.90, 0.0, 1.0);
	vec3 rim_glow = vfx_thermal_shift_ramp(
		rim_heat,
		ink_base,
		vec3(0.04, 0.34, 0.88),
		pool_caustic.rgb,
		vec3(0.92, 0.99, 1.0),
		mix(2.2, 2.9, style_mode)
	);

	vec3 ba_col = ink_base
		+ vec3(0.04, 0.42, 0.92) * (caust * 0.72 + capillary * 0.35)
		+ rim_glow * clamp(etched_rim * 0.95 + contact_rim * 0.85, 0.0, 1.0);

	vec3 prism = vfx_prism_spectrum(r * 1.2 + edge_noise * 0.9 - t * 0.25);
	vec3 bb_col = mix(ba_col, ink_base + mix(vec3(0.06, 0.45, 0.96), prism, 0.42) * (caust * 0.95 + etched_rim * 1.85), 0.46);

	ALBEDO = mix(ba_col, bb_col, style_mode) * clamp(intensity, 0.5, 1.35);
	// High-contrast obsidian ink interior alpha (~0.76) visibly darkens stone, crisp etched rim on edge.
	float pool_alpha = puddle_mask * (0.76 + caust * 0.12) + outer_rim * 0.88 + inner_etch * rune_notch * 0.45 + contact_rim * 0.65;
	ALPHA = clamp(pool_alpha * fade * max(depth_soft, contact_rim * 0.85) * alpha_scale, 0.0, 0.88);
}
