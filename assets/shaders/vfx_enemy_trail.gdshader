shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

#include "res://assets/shaders/vfx_enemy_common.gdshaderinc"

// 0 = Sorrow mist/droplet wake
// 1 = Sloth viscous amber silk ribbon
// 2 = Wrath ember/ash flame tail
// 3 = Flawless obsidian-gold crescent blade / verdict trace
// 4 = Crown prism energy tether
uniform int trail_mode = 0;
uniform float preset_surge : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform vec4 primary_color : source_color = vec4(0.18, 0.72, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.85, 0.96, 1.0, 1.0);

void fragment() {
	float t = TIME + time_offset;
	float surge = preset_surge;
	float u = UV.x; // 0 = head/leading edge, 1 = tail/trailing fade (or radial for crescent)
	float v = UV.y; // 0..1 across width
	float center_d = abs(v * 2.0 - 1.0);

	float alpha = 0.0;
	vec3 col = primary_color.rgb;

	if (trail_mode == 3) {
		// FLAWLESS CRESCENT BLADE WAVE: razor-sharp bright leading arc + noisy dark-gold trailing shear
		float arc_fade = sin(clamp(u, 0.0, 1.0) * 3.14159265);
		float n_shear = vfx_fbm2(vec2(u * 8.0, v * 5.0 - t * 6.5));
		// v = 0 is inner trailing edge, v = 1 is razor outer leading edge
		float leading_edge = smoothstep(0.72, 0.98, v) * (1.0 - smoothstep(0.985, 1.0, v));
		float blade_body = smoothstep(0.12 + n_shear * 0.34, 0.88, v);
		float gold_filigree = smoothstep(0.55, 0.92, sin(u * 26.0 - t * 8.0 + n_shear * 4.0) * 0.5 + 0.5);
		float mask = arc_fade * clamp(blade_body * 0.72 + leading_edge * 1.1, 0.0, 1.2);
		col = mix(primary_color.rgb * 0.85, core_color.rgb, clamp(leading_edge * 1.15 + gold_filigree * 0.32, 0.0, 1.0));
		col *= mix(1.85, 2.65, surge);
		alpha = clamp(mask * mix(0.88, 1.0, surge), 0.0, 1.0);
	} else if (trail_mode == 4) {
		// CROWN PRISM TETHER: braided obsidian-gold energy filaments with traveling pulses
		float wave = sin(u * 20.0 - t * 7.5);
		float strand_a = 1.0 - smoothstep(0.0, 0.32, abs((v * 2.0 - 1.0) - wave * 0.32));
		float strand_b = 1.0 - smoothstep(0.0, 0.32, abs((v * 2.0 - 1.0) + wave * 0.32));
		float core_beam = 1.0 - smoothstep(0.0, 0.24, center_d);
		float pulse = 0.55 + 0.45 * sin(u * 14.0 - t * 11.0);
		float ends = smoothstep(0.0, 0.08, u) * smoothstep(1.0, 0.90, u);
		float power = (core_beam * 0.85 + max(strand_a, strand_b) * (0.65 + 0.45 * pulse)) * ends;
		col = mix(primary_color.rgb, core_color.rgb, core_beam * 0.75 + pulse * 0.25) * mix(1.5, 2.2, surge);
		alpha = clamp(power * mix(0.75, 0.95, surge), 0.0, 1.0);
	} else {
		// Directional projectile trails (Sorrow mist / Sloth silk / Wrath embers)
		float flow_speed = trail_mode == 1 ? 2.4 : (trail_mode == 2 ? 7.5 : 5.2);
		float n1 = vfx_fbm2(vec2(u * 4.5 - t * flow_speed, v * 3.8));
		float n2 = vfx_vnoise2(vec2(u * 14.0 - t * flow_speed * 1.6, v * 9.0));

		float taper = pow(clamp(1.0 - u, 0.0, 1.0), mix(1.35, 0.95, surge));
		float head_in = smoothstep(0.0, 0.08, u);
		float width_profile = mix(0.85, 0.22, u);
		float edge_erode = 1.0 - smoothstep(width_profile * 0.25, width_profile, center_d + (n1 - 0.5) * mix(0.45, 0.65, surge));
		float spine = (1.0 - smoothstep(0.0, 0.28 * (1.0 - u * 0.65), center_d)) * taper;

		// Mode-specific texture micro-details
		float detail = 0.0;
		if (trail_mode == 0) {
			// Sorrow: fine spray droplets + silky mist
			detail = smoothstep(0.68, 0.92, n2) * taper * (0.6 + 0.6 * surge);
		} else if (trail_mode == 1) {
			// Sloth: stretched golden honey threads
			float thread = 1.0 - smoothstep(0.0, 0.14, abs(sin((v * 3.0 + n1 * 0.7) * 6.2831)));
			detail = thread * taper * (0.7 + 0.5 * surge);
		} else {
			// Wrath: flickering ember sparks & violent flame tongue
			detail = smoothstep(0.62, 0.88, n2) * taper * (1.0 + 0.7 * surge);
		}

		float mask = head_in * clamp(edge_erode * taper * 0.72 + spine * 0.85 + detail * 0.65, 0.0, 1.25);
		col = mix(primary_color.rgb, core_color.rgb, clamp(spine * 0.82 + detail * 0.5, 0.0, 1.0));
		col *= mix(1.35, 2.05, surge);
		alpha = clamp(mask * mix(0.72, 0.95, surge), 0.0, 1.0);
	}

	ALBEDO = col;
	ALPHA = alpha;
}
