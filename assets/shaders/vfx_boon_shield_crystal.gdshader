shader_type canvas_item;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Obsidian Crystal Faceted First-Person Shield Rim & Counter Wave Shader (Round 2 Refined)
// Restrained Ultra-1 obsidian crystal bevels + fine hairline cleavage facets (no bulky sci-fi honeycomb),
// localized violet-silver impact ripple without AgX white blowout, and razor crystal shatter wave.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform float active_amount : hint_range(0.0, 1.0) = 0.0;
uniform float impact_amount : hint_range(0.0, 1.0) = 0.0;
uniform float charged_amount : hint_range(0.0, 1.0) = 0.0;
uniform float raised_amount : hint_range(0.0, 1.0) = 0.0;
uniform float counter_progress : hint_range(0.0, 1.0) = 0.0;
uniform float counter_active : hint_range(0.0, 1.0) = 0.0;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float age = 0.0;
uniform vec2 impact_uv = vec2(0.18, 0.42);
uniform vec4 accent_color : source_color = vec4(0.68, 0.40, 1.0, 1.0);
uniform vec4 rim_highlight : source_color = vec4(0.92, 0.85, 1.0, 1.0);

float shield_oct_sdf(vec2 p) {
	vec2 q = abs(p);
	float box_d = max(q.x - 0.89, q.y - 0.87);
	float diag_d = (q.x + q.y) * 0.70710678 - 1.04;
	return max(box_d, diag_d);
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv * 2.0 - 1.0;
	vec2 aspect_p = vec2(p.x * 1.7778, p.y);

	// Dual-scale crystal cleavage: fine oblique obsidian Voronoi facets + razor-thin hexagonal hairlines.
	vec2 hex = vfx_hex_grid(aspect_p * 8.5);
	float hex_hairline = 1.0 - smoothstep(0.008, 0.032, hex.x);
	vec2 vor = vfx_voronoi_caustics(aspect_p * 4.2 + vec2(1.3, 0.7), 0.0);
	float cleavage_line = pow(vor.x, 2.2);
	float crystal_edge = clamp(hex_hairline * 0.58 + cleavage_line * 0.75, 0.0, 1.0);
	float facet_id = hex.y;

	vec3 out_col = vec3(0.0);
	float out_alpha = 0.0;

	if (active_amount > 0.001) {
		float d = shield_oct_sdf(p);
		// Center aiming viewport (d < -0.17) stays 100% transparent & unobstructed.
		float rim_band = smoothstep(-0.17, -0.01, d);
		float bevel_line = exp(-pow((d + 0.032) / 0.009, 2.0));
		float outer_bevel = exp(-pow((d - 0.025) / 0.014, 2.0));
		float inner_hairline = exp(-pow((d + 0.095) / 0.0055, 2.0));

		// Localized hit impact ripple radiating crisply across crystal facets (clamped for AgX).
		float imp_dist = length((uv - impact_uv) * vec2(1.7778, 1.0));
		float imp_wave_r = (1.0 - impact_amount) * 0.85;
		float imp_ring = exp(-pow((imp_dist - imp_wave_r) / 0.055, 2.0)) * impact_amount * smoothstep(-0.24, -0.02, d);
		float imp_facet = smoothstep(0.50, 0.92, sin(facet_id * 16.0 + imp_dist * 10.0) * 0.5 + 0.5) * imp_ring;

		float charge_pulse = (0.50 + 0.50 * sin(age * 7.2 + facet_id * 6.28)) * charged_amount;

		// Beveled obsidian crystal refraction ONLY in the perimeter rim band.
		vec2 facet_n = normalize(p + vec2(1e-4)) * (0.40 + 0.60 * facet_id);
		vec2 refract_off = facet_n * (0.008 + impact_amount * 0.010) * mix(1.0, 1.40, style_mode) * rim_band * active_amount;
		vec3 bg = vfx_refract_screen(screen_tex, SCREEN_UV, refract_off, mix(0.06, 0.36, style_mode));

		// Dark matte obsidian glass rim with facet shade variation.
		float facet_shade = 0.72 + 0.28 * sin(facet_id * 12.0 + p.x * 3.0 - p.y * 2.0);
		vec3 obsidian_glass = mix(bg * vec3(0.46, 0.40, 0.64) * facet_shade, vec3(0.035, 0.018, 0.075), 0.56);
		float lattice = crystal_edge * rim_band * (0.48 + charge_pulse * 0.68 + imp_ring * 1.15 + raised_amount * 0.45);

		// B-A: Restrained Ultra-1 Obsidian Crystal (deep obsidian + crisp amethyst Fresnel bevels).
		vec3 ba_col = obsidian_glass
			+ accent_color.rgb * (bevel_line * 0.88 + outer_bevel * 0.52 + inner_hairline * 0.55 + lattice * 0.82 + charge_pulse * rim_band * 0.30)
			+ rim_highlight.rgb * (bevel_line * 0.42 + imp_ring * 0.88 + imp_facet * 0.72 + raised_amount * bevel_line * 0.45);

		// B-B: High-contrast Ethereal Mind-Prism crystal rim with jewel dispersion veins.
		vec3 prism = vfx_prism_spectrum(facet_id * 1.3 + d * 2.8 - age * 0.35);
		vec3 bb_col = mix(obsidian_glass, vec3(0.04, 0.02, 0.12), 0.32)
			+ mix(accent_color.rgb, prism, 0.52) * (bevel_line * 1.15 + outer_bevel * 0.78 + inner_hairline * 0.82 + lattice * 1.25 + charge_pulse * rim_band * 0.48)
			+ mix(rim_highlight.rgb, prism, 0.38) * (bevel_line * 0.55 + imp_ring * 1.10 + imp_facet * 0.92);

		float shield_a = clamp(
			rim_band * (0.46 + impact_amount * 0.16 + charge_pulse * 0.12)
			+ bevel_line * 0.76
			+ outer_bevel * 0.44
			+ inner_hairline * 0.48
			+ lattice * 0.52
			+ imp_ring * 0.55,
			0.0, 0.88
		) * active_amount;

		out_col = mix(ba_col, bb_col, style_mode);
		out_alpha = shield_a;
	}

	// Razor-sharp crystalline counter shatter wave (clean refracting shock front + cleavage glints).
	if (counter_active > 0.001) {
		vec2 cp = (uv - vec2(0.5, 0.54)) * vec2(1.7778, 1.0);
		float cr = length(cp);
		float wave_r = mix(0.14, 1.42, counter_progress);
		float wave_r2 = mix(0.06, 1.15, max(0.0, counter_progress - 0.12));
		float w1 = exp(-pow((cr - wave_r) / 0.028, 2.0));
		float w2 = exp(-pow((cr - wave_r2) / 0.018, 2.0)) * 0.55;
		float shard_glint = cleavage_line * exp(-pow((cr - wave_r) / 0.085, 2.0));
		float fade_c = (1.0 - counter_progress) * counter_active;

		vec2 c_dir = cr > 1e-4 ? (cp / cr) : vec2(1.0, 0.0);
		vec3 bg_c = vfx_refract_screen(screen_tex, SCREEN_UV, c_dir * (w1 * 0.020 + w2 * 0.010) * fade_c, mix(0.08, 0.42, style_mode));
		vec3 prism_c = vfx_prism_spectrum(cr * 1.8 - counter_progress * 1.5);
		vec3 wave_col = mix(accent_color.rgb, prism_c, style_mode * 0.58);
		vec3 c_col = bg_c * 0.88 + wave_col * (w1 * 1.05 + w2 * 0.72 + shard_glint * 0.95) + rim_highlight.rgb * (w1 * 0.62);
		float c_a = clamp((w1 * 0.74 + w2 * 0.45 + shard_glint * 0.58) * fade_c, 0.0, 0.88);

		out_col = mix(out_col, c_col, clamp(c_a / max(out_alpha + c_a, 1e-4), 0.0, 1.0));
		out_alpha = clamp(out_alpha + c_a * (1.0 - out_alpha * 0.5), 0.0, 0.92);
	}

	COLOR = vec4(out_col, out_alpha);
}
