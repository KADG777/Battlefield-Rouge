shader_type canvas_item;
// Red edge vignette for taking damage, natively fused with restrained
// two-stage matte obsidian crystal low-HP framing. The centre stays clear
// (>70% FOV) so the player keeps aiming through it cleanly.

uniform vec3 tint : source_color = vec3(0.72, 0.03, 0.02);
// 0 = screen centre, 1 = edge midpoints (corners reach ~1.41).
uniform float clear_radius : hint_range(0.0, 1.2) = 0.35;
uniform float edge_radius : hint_range(0.0, 1.6) = 0.95;
// Leaves a little of the scene visible even at the strongest hit.
uniform float max_strength : hint_range(0.0, 1.0) = 0.9;

uniform vec3 low_hp_tint : source_color = vec3(0.46, 0.05, 0.07);
uniform vec3 obsidian_rim_tint : source_color = vec3(0.06, 0.02, 0.03);
uniform float low_hp_strength : hint_range(0.0, 1.0) = 0.0;
uniform float critical_strength : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_time = 0.0;
uniform float impact_flash : hint_range(0.0, 1.0) = 0.0;
uniform float reduced_motion : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 from_centre = UV - vec2(0.5);
	float dist = length(from_centre) * 2.0;
	float low_weight = clamp(low_hp_strength / max(COLOR.a, 0.001), 0.0, 1.0);
	float eff_clear = mix(clear_radius, max(clear_radius, 0.62), low_weight);
	float eff_edge = mix(edge_radius, max(edge_radius, 1.18), low_weight);
	// Keep the central aim region (>65% FOV) strictly clean even during strong hits.
	float mask = smoothstep(eff_clear, eff_edge, dist) * max_strength;

	vec3 final_rgb = mix(tint, low_hp_tint, low_weight);
	float outer_rim = smoothstep(0.92, 1.38, dist);
	final_rgb = mix(final_rgb, obsidian_rim_tint, outer_rim * low_weight * (0.35 + 0.30 * critical_strength));

	float facet_alpha = 0.0;
	float angle = atan(from_centre.y, from_centre.x);
	if (critical_strength > 0.001 && low_hp_strength > 0.001 && dist > 0.84) {
		float rim_band = smoothstep(0.84, 1.24, dist);
		float sector = abs(fract(angle * (6.0 / 3.14159265) + 0.5) - 0.5) * 2.0;
		float bevel_ridge = pow(1.0 - sector, 4.0);
		float shimmer = 0.65 + 0.35 * sin(pulse_time * 2.4 + floor(angle * (6.0 / 3.14159265)) * 1.7);
		float facet = bevel_ridge * shimmer * rim_band * critical_strength * min(low_hp_strength * 2.5, 1.0);
		vec3 facet_tint = vec3(0.62, 0.14, 0.17);
		final_rgb = mix(final_rgb, facet_tint, clamp(facet * 0.45, 0.0, 0.45));
		facet_alpha = facet * 0.11;
	}

	// Instant high-contrast scarlet impact flash + outer 25% crystal prism fracture glint.
	float impact_alpha = 0.0;
	if (impact_flash > 0.001 && dist > 0.72) {
		float edge_band = smoothstep(0.72, 1.16, dist);
		float prism_sector = abs(fract(angle * (8.0 / 3.14159265) + 0.25) - 0.5) * 2.0;
		float crack_ridge = pow(1.0 - prism_sector, 5.0) * smoothstep(0.78, 1.26, dist);
		// Subtle cool-crimson edge chromatic split strictly on the outer crystal rim.
		float split_weight = (1.0 - reduced_motion * 0.7) * crack_ridge * impact_flash;
		vec3 scarlet_flash = vec3(0.98, 0.16, 0.15);
		vec3 crystal_glint = vec3(1.0, 0.56, 0.48);
		final_rgb = mix(final_rgb, scarlet_flash, clamp(edge_band * impact_flash * 0.78, 0.0, 0.82));
		final_rgb = mix(final_rgb, crystal_glint, clamp(split_weight * 0.65, 0.0, 0.65));
		impact_alpha = (edge_band * 0.38 + crack_ridge * 0.24) * impact_flash;
	}

	COLOR = vec4(final_rgb, clamp(COLOR.a * mask + facet_alpha + impact_alpha, 0.0, max_strength));
}
