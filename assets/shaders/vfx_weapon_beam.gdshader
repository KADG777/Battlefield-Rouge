shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

#include "res://assets/shaders/vfx_weapon_common.gdshaderinc"

// Dual-helix refracting prism laser beam with thermal shift and high-voltage arcs.
// Tuned for both first-person grazing axis view and third-person side profiles.
uniform vec4 cold_outer : source_color = vec4(0.14, 0.56, 1.0, 1.0);
uniform vec4 cold_mid : source_color = vec4(0.42, 0.90, 1.0, 1.0);
uniform vec4 hot_outer : source_color = vec4(1.0, 0.28, 0.06, 1.0);
uniform vec4 hot_mid : source_color = vec4(1.0, 0.74, 0.20, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.99, 0.96, 1.0);
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float layer_mode : hint_range(0.0, 2.0) = 0.0; // 0 = incandescent core, 1 = helical prism sheath, 2 = outer arc veil
uniform float hdr_peak : hint_range(1.0, 24.0) = 10.5;
uniform float beam_length : hint_range(0.1, 120.0) = 16.0;
uniform float arc_intensity : hint_range(0.0, 3.0) = 1.05;
uniform float opacity : hint_range(0.0, 2.0) = 1.0;
uniform float soft_distance : hint_range(0.0, 1.5) = 0.06;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

void fragment() {
	float along = UV.y;
	float dist_m = along * beam_length;
	float view_dot = abs(dot(normalize(NORMAL), normalize(VIEW)));

	// Tight core entry right at the lens, soft ramp for outer helical/arc sheaths so they never bloat in front of FPV lens
	float near_ramp = (layer_mode < 0.5) ? 0.005 : 0.035;
	float end_fade = smoothstep(0.0, near_ramp, along) * smoothstep(1.0, 0.985, along);
	float h = clamp(heat, 0.0, 1.0);
	vec3 outer_c = mix(cold_outer.rgb, hot_outer.rgb, smoothstep(0.15, 0.95, h));
	vec3 mid_c = mix(cold_mid.rgb, hot_mid.rgb, smoothstep(0.10, 0.90, h));

	float flow_speed = mix(7.5, 16.0, h);
	float energy_val = 0.0;
	float core_val = 0.0;
	vec3 extra_prism = vec3(0.0);

	if (layer_mode < 0.5) {
		// Layer 0: Blazing solid-core laser spine that stays vividly legible down the barrel axis
		float tube_core = mix(0.42, 1.0, pow(clamp(view_dot, 0.0, 1.0), 0.78));
		float pulse = 0.88 + 0.12 * sin(dist_m * 4.5 - TIME * flow_speed * 2.2);
		energy_val = tube_core * pulse;
		core_val = clamp(0.65 + 0.35 * tube_core, 0.0, 1.0);
	} else if (layer_mode < 1.5) {
		// Layer 1: Dual counter-rotating helical refraction ribbons + chromatic Fresnel rim
		float theta = UV.x * 6.2831853;
		float helix_a = sin(theta * 2.0 + dist_m * 2.2 - TIME * flow_speed * 1.15) * 0.5 + 0.5;
		float helix_b = sin(theta * 3.0 - dist_m * 1.7 - TIME * flow_speed * 0.85) * 0.5 + 0.5;
		float ribbon = pow(helix_a, 2.2) * 0.78 + pow(helix_b, 2.8) * 0.62;
		float turb = vfx_fbm(vec2(UV.x * 4.0 + TIME * 0.5, dist_m * 0.75 - TIME * flow_speed * 0.65));
		float tube_soft = mix(0.32, 1.0, pow(clamp(view_dot, 0.0, 1.0), 0.55));
		float fres = pow(clamp(1.0 - view_dot, 0.0, 1.0), 2.1);
		energy_val = (ribbon * (0.62 + 0.55 * turb) * tube_soft) + fres * 0.42 * (0.45 + 0.55 * ribbon);
		core_val = clamp(ribbon * tube_soft * 0.72, 0.0, 1.0);
		vec3 disp = vec3(
			sin(theta + dist_m * 1.3 - TIME * 4.5) * 0.5 + 0.5,
			sin(theta + dist_m * 1.3 - TIME * 4.5 + 2.1) * 0.5 + 0.5,
			sin(theta + dist_m * 1.3 - TIME * 4.5 + 4.2) * 0.5 + 0.5
		);
		extra_prism = mix(outer_c, disp, 0.38) * fres * 1.65;
	} else {
		// Layer 2: Razor-thin crackling outer electric arcs (sharp filaments, never a hazy white cloud)
		float distort = vfx_fbm(vec2(UV.x * 3.2, dist_m * 0.85 - TIME * flow_speed * 1.15));
		float arc1 = pow(vfx_ridged(vec2(UV.x * 3.8 + distort * 1.4, dist_m * 1.05 - TIME * flow_speed * 1.55)), 6.2);
		float arc2 = pow(vfx_ridged(vec2(UV.x * 6.0 - distort * 1.1, dist_m * 1.45 - TIME * flow_speed * 2.1)), 6.8);
		float pulse = 0.65 + 0.35 * sin(dist_m * 2.4 - TIME * 24.0);
		float rim_only = smoothstep(0.12, 0.72, 1.0 - view_dot * 0.65);
		energy_val = (arc1 + arc2 * 0.85) * pulse * rim_only * arc_intensity;
		core_val = clamp(energy_val * 0.72, 0.0, 1.0);
		extra_prism = mix(vec3(0.28, 0.86, 1.0), vec3(1.0, 0.62, 0.16), h) * energy_val * 1.55;
	}

	vec3 rgb = vfx_hdr_ramp(core_val, outer_c, mid_c, core_color.rgb, hdr_peak);
	rgb += extra_prism;

	float depth_fade = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float final_alpha = clamp(energy_val * end_fade * opacity * depth_fade * COLOR.a, 0.0, 1.0);

	ALBEDO = rgb * COLOR.rgb;
	ALPHA = final_alpha;
}
