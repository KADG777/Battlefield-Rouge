shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "res://assets/shaders/vfx_weapon_common.gdshaderinc"

// Ground molten prism scorch patch (mode = 0) & casing mine radar pulse ring (mode = 1).
uniform vec4 char_color : source_color = vec4(0.03, 0.025, 0.04, 1.0);
uniform vec4 outer_ember : source_color = vec4(0.95, 0.32, 0.08, 1.0);
uniform vec4 mid_ember : source_color = vec4(1.0, 0.72, 0.24, 1.0);
uniform vec4 core_ember : source_color = vec4(1.0, 0.96, 0.85, 1.0);
uniform vec4 prism_accent : source_color = vec4(0.32, 0.86, 1.0, 1.0);
uniform float mode : hint_range(0.0, 1.0) = 0.0;
uniform float life_ratio : hint_range(0.0, 1.0) = 1.0; // 1 = fresh molten, 0 = cooled/expired
uniform float hdr_peak : hint_range(1.0, 16.0) = 6.5;
uniform float pulse_phase : hint_range(0.0, 100.0) = 0.0;
uniform float armed_amount : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);

	if (mode < 0.5) {
		// Mode 0: Organic molten Voronoi scorch patch — zero hard hexagonal plastic edge!
		float edge_noise = vfx_fbm(p * 3.2 + vec2(pulse_phase * 0.1, -pulse_phase * 0.08));
		float warped_r = r + (edge_noise - 0.5) * 0.32;
		float patch_mask = smoothstep(0.92, 0.36, warped_r);

		// Voronoi glowing fissures inside charred obsidian glass crust
		float v_edge = vfx_voronoi_edge(p * 4.4 + vec2(edge_noise * 0.45));
		float crack_mask = (1.0 - smoothstep(0.0, 0.14, v_edge)) * smoothstep(0.86, 0.18, warped_r);
		float heat_wave = 0.72 + 0.28 * sin(TIME * 4.5 + p.x * 6.0 - p.y * 5.0);
		float cool = pow(clamp(life_ratio, 0.0, 1.0), 0.72);
		float ember_heat = clamp(crack_mask * (0.45 + 0.55 * (1.0 - warped_r)) * heat_wave * cool, 0.0, 1.0);

		// Subtle cyan-violet crystalline rim fracture along outer scorched boundary
		float rim_ring = exp(-pow((warped_r - 0.66) / 0.10, 2.0)) * (0.35 + 0.65 * edge_noise) * cool;

		vec3 ember_rgb = vfx_hdr_ramp(ember_heat, outer_ember.rgb, mid_ember.rgb, core_ember.rgb, hdr_peak);
		vec3 final_rgb = mix(char_color.rgb, ember_rgb, clamp(ember_heat * 1.4, 0.0, 1.0));
		final_rgb += prism_accent.rgb * rim_ring * 2.4;

		float alpha = clamp((patch_mask * 0.86 + crack_mask * 0.45 + rim_ring * 0.4) * smoothstep(0.0, 0.18, life_ratio), 0.0, 0.96);
		ALBEDO = final_rgb;
		ALPHA = alpha;
	} else {
		// Mode 1: Crystal Casing Mine holographic ground radar & pulse perimeter ring
		float n = vfx_fbm(vec2(cos(ang) * 3.0, sin(ang) * 3.0 + TIME * 0.6));
		// Outer tactical segmented perimeter ring
		float outer_ring = exp(-pow((r - 0.90) / 0.024, 2.0));
		float ticks = smoothstep(0.25, 0.75, sin(ang * 12.0 + TIME * 0.8));
		// Expanding sonar pulse wave
		float pulse_r = fract(TIME * 0.75 + pulse_phase * 0.1);
		float sonar_ring = exp(-pow((r - mix(0.14, 0.90, pulse_r)) / 0.032, 2.0)) * (1.0 - pulse_r);
		// Rotating subtle scan sweep sector
		float sweep_ang = mod(ang - TIME * 2.4, 6.2831853);
		float sweep = smoothstep(1.25, 0.0, sweep_ang) * smoothstep(0.91, 0.14, r) * smoothstep(0.08, 0.22, r) * 0.24;

		float energy = (outer_ring * (0.55 + 0.45 * ticks) + sonar_ring * 0.95 + sweep) * (0.35 + 0.65 * armed_amount);
		float heat = clamp(sonar_ring * 0.85 + outer_ring * 0.55, 0.0, 1.0);
		vec3 col = vfx_hdr_ramp(heat, outer_ember.rgb, mid_ember.rgb, core_ember.rgb, hdr_peak * 0.65);
		col += prism_accent.rgb * outer_ring * (1.0 - ticks) * 1.1;

		float alpha = clamp(energy * (0.85 + 0.15 * n) * smoothstep(1.0, 0.93, r), 0.0, 0.92);
		ALBEDO = col;
		ALPHA = alpha;
	}
}
