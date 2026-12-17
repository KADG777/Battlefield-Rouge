shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

#include "res://assets/shaders/vfx_enemy_common.gdshaderinc"

// 3D Faceted Obsidian & Amber-Crystal Bastion Shield Halo Shader (fixes 2D->3D mismatch).
// Uses local 3D geometry coordinates (carved_halo_mesh has no UVs), hard-faceted
// obsidian body contrast, Voronoi crystal cleavage veins, thermal HDR bevel glints,
// Reverse-Z depth soft fade, and glowing world-intersection contact rims.

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform float active_amount : hint_range(0.0, 1.0) = 0.92;
uniform float charged_amount : hint_range(0.0, 1.0) = 0.72;
uniform float raised_amount : hint_range(0.0, 1.0) = 0.85;
uniform float impact_amount : hint_range(0.0, 1.0) = 0.0;
uniform float age = 0.0;
uniform int realm_id : hint_range(0, 3) = 0; // 0=Sloth amber, 1=Wrath, 2=Fear, 3=Sorrow
uniform vec4 obsidian_color : source_color = vec4(0.038, 0.028, 0.022, 1.0);
uniform vec4 accent_color : source_color = vec4(0.95, 0.72, 0.22, 1.0);
uniform vec4 rim_highlight : source_color = vec4(1.0, 0.94, 0.68, 1.0);
uniform float hdr_peak : hint_range(1.0, 16.0) = 5.4;
uniform float soft_distance : hint_range(0.0, 1.0) = 0.16;
uniform float intersection_width : hint_range(0.0, 0.5) = 0.14;

varying vec3 v_local_pos;

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	// Hard-cut crystal facet normal derived directly from 3D geometry derivatives
	vec3 facet_n = vfx_flat_facet_normal(VERTEX, NORMAL);
	float ndv = clamp(abs(dot(facet_n, normalize(VIEW))), 0.0, 1.0);
	float fres = vfx_fresnel(ndv, 2.35);

	// Polar coordinates on the carved 3D ring (independent of mesh UVs)
	float ang = atan(v_local_pos.z, v_local_pos.x);
	float rad = length(v_local_pos.xz);
	float ridge_crest = smoothstep(0.45, 0.72, rad) + smoothstep(0.02, 0.075, abs(v_local_pos.y));

	// Procedural crystal cleavage & traveling energy pulses along ring circumference
	vec2 ring_uv = vec2(ang * 2.54648, v_local_pos.y * 8.0 + rad * 3.5);
	vec2 vor = vfx_voronoi2(ring_uv * 2.4 + vec2(age * 0.18, 0.0));
	float crack_vein = 1.0 - smoothstep(0.015, 0.11, vor.y);
	float facet_id = vfx_hash21(floor(ring_uv * 2.4));

	// Synchronized rotating rune pulse driven by runtime `age` uniform (plus TIME fallback)
	float t = age + TIME * 0.45;
	float pulse_wave = 0.5 + 0.5 * sin(ang * 4.0 - t * 3.8 + facet_id * 1.4);
	float pulse_sharp = pow(pulse_wave, 3.2) * (0.45 + 0.55 * charged_amount);

	// Hard-cut directional facet bevel shading (dark obsidian mineral body, V < 0.20)
	float facet_key = clamp(dot(facet_n, normalize(vec3(0.45, 0.78, 0.42))) * 0.5 + 0.5, 0.0, 1.0);
	vec3 obsidian_body = obsidian_color.rgb * (0.55 + 0.75 * facet_key) + accent_color.rgb * (0.04 * facet_key);

	// Thermal-shifted crystalline bevel + cleavage veins entering AgX glow cleanly
	float vein_heat = clamp(crack_vein * (0.52 + 0.48 * pulse_sharp) + fres * (0.62 + 0.25 * raised_amount) + impact_amount * 0.55, 0.0, 1.0);
	vec3 thermal_col = vfx_realm_thermal_ramp(vein_heat, realm_id, hdr_peak);
	vec3 custom_tint = mix(accent_color.rgb, rim_highlight.rgb, smoothstep(0.45, 0.95, vein_heat));
	vec3 energy_col = mix(thermal_col, custom_tint * mix(0.85, hdr_peak, pow(vein_heat, 1.8)), 0.42);

	// Reverse-Z depth soft fade + crystalline intersection rim on wall/pillar contact
	float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float contact_rim = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, intersection_width, 2.0);

	float edge_energy = clamp(fres * 0.85 + crack_vein * (0.42 + 0.58 * pulse_sharp) + ridge_crest * 0.22, 0.0, 1.25);
	vec3 final_col = obsidian_body
		+ energy_col * (edge_energy * 0.68 + impact_amount * 0.55)
		+ rim_highlight.rgb * (contact_rim * hdr_peak * 0.75);

	float body_alpha = clamp((0.78 + fres * 0.20 + crack_vein * 0.14 + contact_rim * 0.45) * active_amount, 0.0, 0.96);
	ALBEDO = final_col * COLOR.rgb;
	ALPHA = clamp(body_alpha * depth_soft * COLOR.a, 0.0, 1.0);
}
