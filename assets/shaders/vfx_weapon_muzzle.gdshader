shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

#include "res://assets/shaders/vfx_weapon_common.gdshaderinc"

// Asymmetric organic turbulent muzzle flash & muzzle brake flame jets.
// mode = 0: irregular torn combustion tongues (zero symmetric star-sticker look!)
// mode = 1: axial flame jet / brake plume (UV.y = 0 bore -> 1 tip)
// mode = 2: razor-tight refracting prism aperture ring (laser focus lens)
uniform vec4 char_color : source_color = vec4(0.18, 0.018, 0.012, 1.0);
uniform vec4 outer_color : source_color = vec4(0.45, 0.32, 0.95, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.70, 0.25, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);
uniform float hdr_peak : hint_range(1.0, 24.0) = 8.4;
uniform float petal_count : hint_range(2.0, 10.0) = 4.0;
uniform float petal_sharpness : hint_range(0.5, 10.0) = 3.8;
uniform float mode : hint_range(0.0, 2.0) = 0.0;
uniform float seed_phase : hint_range(0.0, 64.0) = 0.0;
uniform float intensity : hint_range(0.0, 2.5) = 1.0;
uniform float thermal_cooling : hint_range(0.0, 1.0) = 0.0;
uniform float arc_amount : hint_range(0.0, 2.5) = 0.45;
uniform float soft_distance : hint_range(0.0, 1.5) = 0.10;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

void fragment() {
	float t = TIME * 18.0 + seed_phase;
	float shape = 0.0;
	float core_heat = 0.0;
	float arc = 0.0;

	if (mode < 0.5) {
		// Mode 0: Irregular multi-harmonic combustion burst — deliberately breaks polar symmetry
		vec2 p = UV * 2.0 - 1.0;
		// Slight off-center recoil bias so flash vents asymmetrically
		vec2 q = p + vec2(sin(seed_phase * 1.7) * 0.08, -0.06);
		float r = length(q);
		float ang = atan(q.y, q.x);

		// Angular & radial turbulent breakup (organic gas jets, never a geometric star polygon)
		float n_warp = vfx_fbm(vec2(cos(ang) * 2.6 + seed_phase, sin(ang) * 2.6 + r * 3.8));
		float a_w = ang + (n_warp - 0.5) * 0.85;

		// Incommensurate harmonics create jagged uneven flame tongues (one long vent, two medium, jagged stubs)
		float h1 = max(0.0, sin(a_w * 1.0 + seed_phase * 0.9));
		float h2 = pow(max(0.0, sin(a_w * 2.0 - seed_phase * 1.3 + 0.7)), 2.2);
		float h3 = pow(max(0.0, cos(a_w * (petal_count * 0.65) + seed_phase * 2.1)), petal_sharpness * 0.75);
		float h4 = pow(max(0.0, sin(a_w * (petal_count + 1.3) - seed_phase * 0.6)), petal_sharpness * 1.15);
		float jet_len = clamp(h1 * 0.24 + h2 * 0.42 + h3 * 0.58 + h4 * 0.46, 0.0, 1.0);

		float max_r = mix(0.14, 0.96, jet_len) * (0.72 + 0.46 * n_warp);
		float body_mask = smoothstep(max_r, max_r * 0.14, r);
		float crisp_turb = vfx_fbm(q * 6.4 + vec2(seed_phase * 1.3, -t * 0.18));
		float torn_edge = smoothstep(0.28 + r * 0.36, 0.82, crisp_turb + (1.0 - r) * 0.52);

		// Razor-tight bore flash point (2-frame AgX white-hot spike) + distinct thermal-cooling outer tongues
		float bore_hot = exp(-r * r * 62.0) * (1.0 - thermal_cooling * 0.55);
		float spike_core = exp(-r * r * 18.0) * smoothstep(0.15, 0.92, jet_len);
		shape = body_mask * torn_edge * 0.88 + bore_hot * 1.15 + spike_core * 0.42;
		float radial_heat = pow(clamp(1.0 - r, 0.0, 1.0), 1.65) * mix(0.74, 0.24, thermal_cooling);
		core_heat = clamp(bore_hot * 1.28 + spike_core * 0.52 + body_mask * torn_edge * radial_heat, 0.0, 1.0);
		arc = pow(vfx_ridged(vec2(ang * 4.2 + seed_phase, r * 8.5 - t * 0.25)), 5.0) * smoothstep(0.92, 0.18, r) * arc_amount;
	} else if (mode < 1.5) {
		// Mode 1: Tapered supersonic axial combustion jet / muzzle brake vent
		float along = clamp(UV.y, 0.0, 1.0);
		float across = abs(UV.x * 2.0 - 1.0);
		float width_profile = mix(0.44, 0.92, smoothstep(0.0, 0.12, along)) * pow(clamp(1.0 - along, 0.0, 1.0), 0.95);
		float n = vfx_fbm(vec2(UV.x * 4.5 + seed_phase, along * 6.8 - t * 0.35));
		float edge = smoothstep(width_profile * (0.74 + 0.38 * n), width_profile * 0.05, across);
		float bore_fade = smoothstep(0.0, 0.035, along);
		float tip_erode = smoothstep(along * 0.92 - 0.10, along * 0.92 + 0.24, n * 0.72 + (1.0 - along) * 0.52);
		shape = edge * bore_fade * tip_erode;
		float axial_cool = pow(clamp(1.0 - along, 0.0, 1.0), 1.45) * mix(1.0, 0.38, thermal_cooling);
		float core_pin = pow(clamp(1.0 - across / max(width_profile, 0.05), 0.0, 1.0), 1.35);
		core_heat = clamp(core_pin * axial_cool + exp(-along * 12.0) * core_pin * (1.0 - thermal_cooling * 0.5) * 0.45, 0.0, 1.0);
		arc = pow(vfx_ridged(vec2(UV.x * 5.8 + seed_phase, along * 9.5 - t * 0.45)), 4.6) * edge * (1.0 - along) * arc_amount;
	} else {
		// Mode 2: Tight crystalline prism aperture ring (laser focus lens, zero white blob!)
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float ang = atan(p.y, p.x);
		float n = vfx_fbm(vec2(cos(ang) * 3.2 + TIME * 2.8, sin(ang) * 3.2 + r * 5.5));
		float ring = exp(-pow((r - 0.58) / 0.085, 2.0)) * (0.55 + 0.45 * sin(ang * 6.0 - TIME * 10.0));
		float inner_pin = exp(-r * r * 68.0) * 0.58;
		arc = pow(vfx_ridged(vec2(ang * 4.5 - TIME * 4.5, r * 9.0)), 5.5) * smoothstep(0.92, 0.22, r) * arc_amount;
		shape = (ring * (0.68 + 0.42 * n) + inner_pin) * smoothstep(0.96, 0.78, r);
		core_heat = clamp(inner_pin * 1.15 + ring * 0.52, 0.0, 1.0);
	}

	vec3 rgb = vfx_thermal_shift_ramp(core_heat, char_color.rgb, outer_color.rgb, mid_color.rgb, core_color.rgb, hdr_peak);
	// Keep outer cooling flame tongues in rich mid-low luminance (V~0.35..0.55) so AgX preserves pure deep crimson
	// contrast against the incandescent white-gold core (zero pink washout).
	float outer_tongue = smoothstep(0.06, 0.45, shape) * (1.0 - smoothstep(0.22, 0.48, core_heat));
	rgb += outer_color.rgb * (outer_tongue * 1.55 + arc * 1.35) + mid_color.rgb * (arc * 0.65);

	float depth_fade = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float final_alpha = clamp((shape + arc * 0.42) * intensity * depth_fade * COLOR.a, 0.0, 1.0);
	ALBEDO = rgb * COLOR.rgb;
	ALPHA = final_alpha;
}
