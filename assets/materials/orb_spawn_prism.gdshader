shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

// Ultra-1 Restrained Matte Obsidian Crystal arrival shader for TalentOrb spawning.
// mode = 0: Octagonal floor crystallization shock-sigil & engraved settling halo.
// mode = 1: Faceted 8-sided refractive crystal prism veil around the rising geode.

uniform int mode = 0;
uniform vec4 accent_color : source_color = vec4(0.88, 0.68, 0.36, 1.0);
uniform vec4 rim_color : source_color = vec4(0.96, 0.91, 0.80, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.5) = 1.0;

const float TAU_ = 6.28318530718;

float band(float d, float w) {
	float feather = fwidth(d) * 1.4 + 0.002;
	return 1.0 - smoothstep(w - feather, w + feather, abs(d));
}

void fragment() {
	vec3 obsidian = vec3(0.045, 0.052, 0.068);
	vec3 crystal_accent = mix(vec3(0.72, 0.77, 0.84), accent_color.rgb, 0.72);
	vec3 glint = mix(crystal_accent, rim_color.rgb, 0.45);

	if (mode == 0) {
		// Floor octagonal shock-sigil expanding and engraving on the ground.
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float ang = atan(p.y, p.x + 0.00001) + progress * 0.45;
		float wedge = TAU_ / 8.0;
		float local_ang = mod(ang + wedge * 0.5, wedge) - wedge * 0.5;
		float oct_r = r * cos(local_ang) / cos(wedge * 0.5);

		float ease_p = 1.0 - pow(1.0 - progress, 2.5);
		float outer_rad = mix(0.16, 0.86, ease_p);
		float inner_rad = mix(0.08, 0.56, smoothstep(0.08, 0.92, progress));

		float outer_ring = band(oct_r - outer_rad, mix(0.028, 0.010, ease_p));
		float inner_ring = band(oct_r - inner_rad, 0.011) * 0.72;
		float corner_mask = 1.0 - smoothstep(0.02, 0.14, abs(abs(local_ang) - wedge * 0.5));
		float corner_notch = band(oct_r - outer_rad, 0.046) * corner_mask * 0.9;

		// Radial chamfer ticks on the 8 axes.
		float tick_line = (1.0 - smoothstep(0.004, 0.014, abs(local_ang)))
			* smoothstep(inner_rad * 0.85, inner_rad + 0.04, oct_r)
			* (1.0 - smoothstep(outer_rad - 0.02, outer_rad + 0.04, oct_r));

		// Subtle dark obsidian disc shadow at the center under the rising orb.
		float base_disc = (1.0 - smoothstep(0.10, outer_rad * 0.92, oct_r)) * (1.0 - progress) * 0.42;
		float edge_fade = 1.0 - smoothstep(0.84, 0.98, r);
		float life_fade = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.58, 1.0, progress));

		float bright = clamp(outer_ring + inner_ring + corner_notch + tick_line * 0.65, 0.0, 1.0);
		vec3 col = mix(obsidian, mix(crystal_accent, glint, outer_ring * 0.6 + corner_notch * 0.5), bright);
		float alpha = (bright * 0.88 + base_disc) * life_fade * edge_fade * opacity;
		ALBEDO = col;
		ALPHA = clamp(alpha, 0.0, 0.90);
	} else {
		// Faceted 8-sided vertical crystal refraction prism veil.
		float v = UV.y; // 0 top, 1 bottom on Godot CylinderMesh
		float height_mask = smoothstep(0.0, 0.24, v) * (1.0 - smoothstep(0.76, 1.0, v));

		// 8 sharp vertical prism ridges around the circumference.
		float facet_u = fract(UV.x * 8.0);
		float ridge_dist = min(facet_u, 1.0 - facet_u);
		float ridge_line = 1.0 - smoothstep(0.0, 0.055, ridge_dist);

		// Diagonal crystal scan band rising from bottom (v=1) toward top (v=0).
		float scan_v = mix(1.05, -0.08, progress);
		float scan_band = band(v - scan_v, 0.14) * 0.85;
		float second_band = band(v - (scan_v + 0.22), 0.06) * 0.48;

		// Fresnel edge highlight: keep interior dark & transparent, catch light on grazing facets.
		float fresnel = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);

		float life_fade = smoothstep(0.0, 0.14, progress) * (1.0 - smoothstep(0.60, 1.0, progress));
		float line_strength = clamp(ridge_line * (0.45 + 0.65 * fresnel) + scan_band * 0.7 + second_band, 0.0, 1.0);
		vec3 col = mix(obsidian, mix(crystal_accent, glint, clamp(fresnel * 0.65 + scan_band * 0.5, 0.0, 1.0)), line_strength);
		float alpha = (fresnel * 0.24 + ridge_line * 0.32 + scan_band * 0.28 + second_band * 0.16)
			* height_mask * life_fade * opacity;
		ALBEDO = col;
		ALPHA = clamp(alpha, 0.0, 0.62);
	}
}
