shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// DOOM Eternal Fractured Obsidian-Char Core & Thermal Magma Fissures Shader.
// Eliminates the hollow translucent red soap-bubble SphereMesh:
//   - T+0..T+2f: white-hot HDR ignition core peaking cleanly into AgX rolloff
//   - T+2..T+16f: dark matte obsidian char crust torn by cooling incandescent veins
//     (vfx_thermal_shift_ramp drives >= 25 deg warm-to-char hue shift)
//   - Reverse-Z vfx_depth_soft() prevents hard clipping into stone floor & pillars.

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.28, 0.06, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.95, 0.80, 1.0);
uniform float refraction_strength : hint_range(0.0, 0.06) = 0.022;
uniform float intensity : hint_range(0.0, 4.5) = 1.45;
uniform float alpha_scale : hint_range(0.0, 1.5) = 1.0;
uniform float soft_distance : hint_range(0.0, 2.0) = 0.35;

varying vec3 local_dir;

void vertex() {
	local_dir = normalize(VERTEX + vec3(1e-5));
	float n1 = vfx_fbm3(local_dir.xy * 3.4 + local_dir.zy * 2.9 + vec2(TIME * 2.4 + time_offset));
	float n2 = vfx_vnoise(local_dir.xz * 7.2 - vec2(TIME * 3.2));
	// Aggressive craggy billow breaks any spherical balloon silhouette.
	VERTEX += NORMAL * ((n1 - 0.45) * 0.44 + (n2 - 0.5) * 0.20) * (0.45 + 0.65 * progress);
}

void fragment() {
	float t = TIME * 2.4 + time_offset;
	float p = clamp(progress, 0.0, 1.0);
	vec2 n_uv = local_dir.xz * 3.8 + vec2(local_dir.y * 3.1, -t * 0.95);
	float n1 = vfx_fbm4(n_uv);
	float n2 = vfx_fbm3(n_uv * 2.4 + vec2(t * 0.7, 3.1));
	vec2 caust = vfx_voronoi_caustics(n_uv * 1.85, t * 1.35);

	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fres = pow(1.0 - ndv, mix(2.3, 1.9, style_mode));
	float life = smoothstep(1.0, 0.26, p);

	// Aggressive lacy tearing: dense ignition core at T+0, torn obsidian-ember wisps by mid-life
	float erosion_cut = mix(0.24, 0.92, pow(p, 0.95));
	float billow_field = n1 * 0.58 + n2 * 0.26 + caust.x * 0.32 + (1.0 - fres) * 0.24;
	float mask = smoothstep(erosion_cut - 0.12, erosion_cut + 0.14, billow_field);
	if (mask * life < 0.015) {
		discard;
	}

	// Internal fissure seams & cooling ignition heat
	float ignition_flash = exp(-p * 7.5);
	float fissure = smoothstep(0.42, 0.86, caust.x * 0.75 + n2 * 0.42);
	float burn_edge = smoothstep(erosion_cut + 0.16, erosion_cut - 0.02, billow_field) * mask;

	// Wide DOOM Eternal blackbody thermal gradient:
	//   deep molten crimson (Hue ~2 deg) -> blazing orange -> golden yellow (Hue ~50 deg) -> tight white-hot core
	vec3 char_col = vec3(0.014, 0.008, 0.012);
	vec3 outer_fire = core_color.r >= core_color.b
		? vec3(0.96, 0.035, 0.025)
		: vec3(core_color.r * 0.45, core_color.g * 0.25, core_color.b * 0.98);
	vec3 mid_col = core_color.r >= core_color.b
		? vec3(1.0, 0.84, 0.08)
		: mix(core_color.rgb, vec3(0.32, 0.96, 1.0), 0.65);
	float local_heat = clamp(
		ignition_flash * (0.76 + 0.28 * ndv)
		+ fissure * (1.0 - p * 0.65) * 0.82
		+ burn_edge * (1.0 - p * 0.45) * 0.56,
		0.0, 1.0
	);
	vec3 fire_rgb = vfx_thermal_shift_ramp(
		local_heat,
		char_col,
		outer_fire,
		mid_col,
		hot_color.rgb,
		mix(3.2, 3.9, style_mode)
	);

	// Pitch-dark obsidian soot crust frames the outer hull while crimson embers rim the char boundary
	float soot_weight = clamp((1.0 - local_heat * 1.45) * (0.64 + 0.36 * fres) * smoothstep(0.03, 0.24, p), 0.0, 0.94);
	vec3 ba_col = mix(fire_rgb, char_col, soot_weight) + outer_fire * (burn_edge * (1.0 - p * 0.5) * 0.85);

	vec3 prism = vfx_prism_spectrum(fres * 1.1 + n1 * 0.95 - t * 0.38);
	vec3 bb_col = mix(ba_col, mix(fire_rgb, prism * 2.2, 0.32), 0.42);

	float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	ALBEDO = mix(ba_col, bb_col, style_mode) * intensity;
	float hull_alpha = clamp((0.46 + fissure * 0.38 + ignition_flash * 0.52 + soot_weight * 0.34), 0.0, 0.94);
	ALPHA = clamp(mask * life * hull_alpha * depth_soft * alpha_scale, 0.0, 0.94);
	if (ALPHA < 0.01) {
		discard;
	}
}
