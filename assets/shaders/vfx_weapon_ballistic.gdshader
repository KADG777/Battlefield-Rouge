shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

#include "res://assets/shaders/vfx_weapon_common.gdshaderinc"

// Volumetric ballistic tracer, crystal projectile energy wake, and rail/lance streak.
// UV.x: 0..1 across width/circumference; UV.y: 0 (head/tip) .. 1 (dissolving tail).
uniform vec4 char_color : source_color = vec4(0.16, 0.025, 0.015, 1.0);
uniform vec4 outer_color : source_color = vec4(0.28, 0.62, 1.0, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.72, 0.28, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.97, 0.90, 1.0);
uniform float hdr_peak : hint_range(1.0, 22.0) = 6.8;
uniform float scroll_speed : hint_range(0.0, 30.0) = 9.5;
uniform float noise_scale : hint_range(0.5, 20.0) = 5.0;
uniform float tail_dissolve : hint_range(0.0, 1.0) = 0.72;
uniform float thermal_cool : hint_range(0.0, 1.0) = 0.0;
uniform float arc_strength : hint_range(0.0, 3.0) = 0.55;
uniform float fresnel_power : hint_range(0.2, 6.0) = 1.65;
uniform float alpha_boost : hint_range(0.1, 3.0) = 1.0;
uniform float radial_mode : hint_range(0.0, 1.0) = 0.0; // 0 = ribbon/cross-card, 1 = cylindrical shell
uniform float soft_distance : hint_range(0.0, 2.0) = 0.25;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	// Radial focus from center line (0 at center, 1 at edge)
	float radial = abs(UV.x * 2.0 - 1.0);
	float center_mask = pow(clamp(1.0 - radial, 0.0, 1.0), 1.35);

	// Cylindrical view-normal core convergence eliminates hard plastic tube silhouette
	float view_dot = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float cyl_core = pow(clamp(view_dot, 0.0, 1.0), fresnel_power);
	float shape_core = mix(center_mask, cyl_core, radial_mode);

	// Dual-frequency axial plasma & prism filaments
	vec2 flow_uv = vec2(UV.x * 2.5, along * noise_scale - TIME * scroll_speed);
	float fbm_val = vfx_fbm(flow_uv);
	float fine_streaks = vfx_fbm(vec2(UV.x * 6.0, along * noise_scale * 2.2 - TIME * scroll_speed * 1.45));

	// High-frequency kinetic arc filaments (stronger in G-B Deadzone Arc preset)
	float arc_wave = sin(along * 26.0 - TIME * 28.0 + fbm_val * 5.0) * 0.5 + 0.5;
	float arc_ridge = pow(vfx_ridged(vec2(UV.x * 4.5 + sin(TIME * 12.0) * 0.3, along * 9.0 - TIME * 16.0)), 3.2);
	float electric = arc_ridge * (0.45 + 0.55 * arc_wave) * arc_strength;

	// Sharp blazing head -> noisy wispy eroding tail (never a blunt cut box!)
	float head_cap = smoothstep(0.0, 0.06, along);
	float head_hot = exp(-along * 7.5);
	float tail_fade = pow(clamp(1.0 - along, 0.0, 1.0), 1.45);
	float erode_threshold = along * tail_dissolve;
	float noise_mask = smoothstep(erode_threshold - 0.18, erode_threshold + 0.22, fbm_val * 0.65 + fine_streaks * 0.35 + (1.0 - along) * 0.35);

	// Combine core + energetic sheath + electric filaments with thermal hue-shift cooling along tail
	float axial_heat = pow(clamp(1.0 - along, 0.0, 1.0), 1.15) * mix(1.0, 0.32, thermal_cool);
	float core_heat = clamp(shape_core * (0.36 + 0.64 * axial_heat + 0.48 * head_hot) + electric * 0.35, 0.0, 1.0);
	float intensity = head_cap * tail_fade * noise_mask * (shape_core + electric * 0.75);

	// Slight prism edge refraction glint on outer graze
	float graze = pow(clamp(1.0 - view_dot, 0.0, 1.0), 2.5) * radial_mode * (1.0 - along) * 0.45;
	vec3 rgb = vfx_thermal_shift_ramp(core_heat, char_color.rgb, outer_color.rgb, mid_color.rgb, core_color.rgb, hdr_peak);
	rgb += outer_color.rgb * (graze * 1.85 + electric * 2.2);
	rgb += core_color.rgb * (head_hot * shape_core * hdr_peak * 0.52 * (1.0 - thermal_cool * 0.6));

	float depth_fade = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float final_alpha = clamp((intensity + graze * 0.35) * alpha_boost * depth_fade * COLOR.a, 0.0, 1.0);

	ALBEDO = rgb * COLOR.rgb;
	ALPHA = final_alpha;
}
