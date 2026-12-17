shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

#include "res://assets/shaders/vfx_weapon_common.gdshaderinc"

// Anti-fluorescent dual-helix refracting prism laser beam with narrow white-hot spine,
// noise-eroded helical arc tearing, 4-stop thermal hue-shift ramp, and Reverse-Z depth softness.
uniform vec4 cold_char : source_color = vec4(0.012, 0.04, 0.24, 1.0);
uniform vec4 cold_outer : source_color = vec4(0.06, 0.28, 1.0, 1.0);
uniform vec4 cold_mid : source_color = vec4(0.32, 0.96, 1.0, 1.0);
uniform vec4 hot_char : source_color = vec4(0.30, 0.015, 0.005, 1.0);
uniform vec4 hot_outer : source_color = vec4(0.95, 0.12, 0.01, 1.0);
uniform vec4 hot_mid : source_color = vec4(1.0, 0.95, 0.20, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.99, 0.84, 1.0);
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float layer_mode : hint_range(0.0, 2.0) = 0.0; // 0 = narrow white-hot core, 1 = eroded helical arc sheath, 2 = outer arc filaments
uniform float hdr_peak : hint_range(1.0, 28.0) = 13.8;
uniform float beam_length : hint_range(0.1, 120.0) = 16.0;
uniform float arc_intensity : hint_range(0.0, 3.0) = 1.15;
uniform float opacity : hint_range(0.0, 2.0) = 1.0;
uniform float soft_distance : hint_range(0.0, 1.5) = 0.28;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

void fragment() {
	float along = UV.y;
	float dist_m = along * beam_length;
	float view_dot = abs(dot(normalize(NORMAL), normalize(VIEW)));

	// Tight core entry right at the lens, soft ramp for outer helical/arc sheaths so they never bloat in front of FPV lens
	float near_ramp = (layer_mode < 0.5) ? 0.005 : 0.035;
	float end_fade = smoothstep(0.0, near_ramp, along) * smoothstep(1.0, 0.985, along);
	float h = clamp(heat, 0.0, 1.0);
	vec3 char_c = mix(cold_char.rgb, hot_char.rgb, smoothstep(0.18, 0.96, h));
	vec3 outer_c = mix(cold_outer.rgb, hot_outer.rgb, smoothstep(0.15, 0.95, h));
	vec3 mid_c = mix(cold_mid.rgb, hot_mid.rgb, smoothstep(0.10, 0.90, h));

	float flow_speed = mix(8.5, 18.0, h);
	float energy_val = 0.0;
	float core_val = 0.0;
	vec3 extra_prism = vec3(0.0);

	if (layer_mode < 0.5) {
		// Layer 0: Razor-narrow white-gold HDR spine (~25% tighter radial falloff, high energy density into AgX)
		float tight_core = pow(clamp(view_dot, 0.0, 1.0), 1.65);
		float micro_flicker = vfx_fbm(vec2(UV.x * 3.0, dist_m * 2.6 - TIME * flow_speed * 2.4));
		float pulse = 0.86 + 0.14 * sin(dist_m * 5.8 - TIME * flow_speed * 2.6);
		energy_val = tight_core * pulse * (0.92 + 0.22 * micro_flicker);
		core_val = clamp(0.68 + 0.36 * tight_core * (0.88 + 0.22 * micro_flicker), 0.0, 1.0);
	} else if (layer_mode < 1.5) {
		// Layer 1: High-frequency counter-rotating helical arcs eroded by ridged noise (tears apart uniform tube)
		float theta = UV.x * 6.2831853;
		float warp = vfx_fbm(vec2(UV.x * 5.5 + TIME * 0.9, dist_m * 1.4 - TIME * flow_speed * 0.95));
		float helix_a = sin(theta * 3.0 + dist_m * 3.4 - TIME * flow_speed * 1.35 + warp * 2.8) * 0.5 + 0.5;
		float helix_b = sin(theta * 5.0 - dist_m * 2.6 - TIME * flow_speed * 1.05 - warp * 2.2) * 0.5 + 0.5;
		float ribbon = pow(helix_a, 3.2) * 0.95 + pow(helix_b, 4.0) * 0.82;
		float arc_tear = pow(vfx_ridged(vec2(UV.x * 6.5 + warp * 1.2, dist_m * 2.1 - TIME * flow_speed * 1.45)), 3.0);
		float erode_cut = smoothstep(0.24, 0.72, ribbon * 0.74 + arc_tear * 0.64 + warp * 0.24);
		float radial_band = pow(clamp(view_dot, 0.0, 1.0), 0.90);
		float fres = pow(clamp(1.0 - view_dot, 0.0, 1.0), 2.1);
		energy_val = (ribbon * 0.88 + arc_tear * 0.78) * erode_cut * (0.28 + 0.72 * radial_band) + fres * erode_cut * 0.48;
		// Keep helical sheath in outer->mid thermal band so AgX preserves pure deep crimson/cobalt contrast vs white-gold core
		core_val = clamp((ribbon * 0.34 + arc_tear * 0.30) * radial_band, 0.0, 0.54);
		extra_prism = outer_c * (fres * erode_cut * 0.78);
	} else {
		// Layer 2: Razor-thin crackling outer thermal arc filaments (pure deep crimson when hot, deep cobalt when cold — zero pink mix)
		float distort = vfx_fbm(vec2(UV.x * 4.2, dist_m * 1.25 - TIME * flow_speed * 1.3));
		float arc1 = pow(vfx_ridged(vec2(UV.x * 5.0 + distort * 1.6, dist_m * 1.65 - TIME * flow_speed * 1.85)), 5.0);
		float arc2 = pow(vfx_ridged(vec2(UV.x * 7.5 - distort * 1.3, dist_m * 2.25 - TIME * flow_speed * 2.4)), 5.6);
		float gap_mask = smoothstep(0.26, 0.74, vfx_fbm(vec2(UV.x * 2.8, dist_m * 0.95 - TIME * flow_speed * 0.8)));
		float pulse = 0.64 + 0.36 * sin(dist_m * 3.1 - TIME * 26.0);
		float rim_only = smoothstep(0.06, 0.76, 1.0 - view_dot * 0.68);
		energy_val = (arc1 + arc2 * 0.92) * gap_mask * pulse * rim_only * arc_intensity;
		core_val = clamp(energy_val * 0.30, 0.0, 0.44);
		extra_prism = outer_c * (energy_val * 0.95);
	}

	float layer_peak = (layer_mode < 0.5) ? hdr_peak : min(hdr_peak * 0.24, 2.6);
	vec3 rgb = vfx_thermal_shift_ramp(core_val, char_c, outer_c, mid_c, core_color.rgb, layer_peak);
	rgb += extra_prism;

	float depth_fade = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float final_alpha = clamp(energy_val * end_fade * opacity * depth_fade * COLOR.a, 0.0, 1.0);

	ALBEDO = rgb * COLOR.rgb;
	ALPHA = final_alpha;
}
