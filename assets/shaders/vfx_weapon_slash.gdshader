shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

#include "res://assets/shaders/vfx_weapon_common.gdshaderinc"

// Mind Blade & deflect arc slash trail: dual-frequency eroded leading edge,
// incandescent razor tip, chromatic prism dispersion outer rim, wispy wake.
// UV.x: 0 (oldest tail) .. 1 (fresh cutting edge)
// UV.y: 0 (blade root/hilt) .. 1 (blade outer razor tip)
uniform vec4 outer_color : source_color = vec4(0.32, 0.54, 1.0, 1.0);
uniform vec4 mid_color : source_color = vec4(0.42, 0.88, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.99, 0.96, 1.0);
uniform vec4 dispersion_color : source_color = vec4(0.84, 0.42, 1.0, 1.0);
uniform float hdr_peak : hint_range(1.0, 20.0) = 8.2;
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float erode_amount : hint_range(0.0, 1.0) = 0.68;
uniform float arc_amount : hint_range(0.0, 2.5) = 0.72;
uniform float soft_distance : hint_range(0.0, 1.5) = 0.20;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

void fragment() {
	float u = clamp(UV.x, 0.0, 1.0); // 0 = old tail, 1 = leading blade
	float v = clamp(UV.y, 0.0, 1.0); // 0 = hilt, 1 = razor tip

	// Dual-frequency tear noise flowing backward along the slash wake
	float n_low = vfx_fbm(vec2(u * 4.5 - TIME * 4.5, v * 3.0));
	float n_high = vfx_fbm(vec2(u * 12.0 - TIME * 9.0, v * 8.0 + n_low * 1.4));
	float slash_streaks = pow(vfx_ridged(vec2(u * 5.0 - TIME * 6.0, v * 11.0 + n_low * 0.8)), 3.2);

	// Razor-sharp leading tip band (v ~ 0.72..0.98) + eroded wispy wake toward root and tail
	float tip_band = smoothstep(0.18, 0.86, v) * smoothstep(1.0, 0.91, v);
	float razor_edge = exp(-pow((v - 0.88) / 0.085, 2.0)) * smoothstep(0.15, 0.95, u);
	float tail_env = pow(u, 1.35) * smoothstep(1.0, 0.95, u);

	// Progressive tail erosion as fade_alpha drops or toward older u
	float dissolve_lvl = (1.0 - u) * erode_amount + (1.0 - fade_alpha) * 0.85;
	float erode_mask = smoothstep(dissolve_lvl - 0.16, dissolve_lvl + 0.24, n_low * 0.58 + n_high * 0.42 + v * 0.28);

	// Prismatic dispersion rim just outside the razor tip
	float prism_rim = exp(-pow((v - 0.955) / 0.045, 2.0)) * smoothstep(0.25, 0.95, u);

	float body = (tip_band * 0.65 + slash_streaks * 0.55 * v) * tail_env * erode_mask;
	float core_heat = clamp(razor_edge * 1.15 + body * 0.55 + slash_streaks * arc_amount * 0.35, 0.0, 1.0);

	vec3 rgb = vfx_hdr_ramp(core_heat, outer_color.rgb, mid_color.rgb, core_color.rgb, hdr_peak);
	rgb += dispersion_color.rgb * prism_rim * hdr_peak * 0.52;
	rgb += core_color.rgb * slash_streaks * arc_amount * tail_env * 1.8;

	float depth_fade = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float final_alpha = clamp((body + razor_edge * 0.85 + prism_rim * 0.55) * fade_alpha * depth_fade * COLOR.a, 0.0, 1.0);

	ALBEDO = rgb * COLOR.rgb;
	ALPHA = final_alpha;
}
