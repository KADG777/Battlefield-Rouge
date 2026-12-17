shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

#include "res://assets/shaders/vfx_enemy_common.gdshaderinc"

// 3-Plane Star-Cross-Section Enemy Trail Shader with Grazing-Angle Fade & Noise Edge Tearing.
// Eliminates orthogonal paper-cardboard cross seams via abs(dot(N, V)) smooth fade,
// jagged FBM edge tearing, thermal cooling from head to tail, and Reverse-Z vfx_depth_soft().
// 0 = Sorrow mist/droplet wake
// 1 = Sloth viscous amber silk ribbon
// 2 = Wrath ember/ash flame tail
// 3 = Flawless obsidian-gold crescent blade / verdict trace
// 4 = Crown prism / sniper energy tether
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform int trail_mode = 0;
uniform float preset_surge : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform vec4 primary_color : source_color = vec4(0.18, 0.72, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.85, 0.96, 1.0, 1.0);
uniform float soft_distance : hint_range(0.0, 1.5) = 0.18;

void fragment() {
	float t = TIME + time_offset;
	float surge = preset_surge;
	float u = UV.x; // 0 = head/leading edge, 1 = tail/trailing fade (or radial for crescent)
	float v = UV.y; // 0..1 across width
	float center_d = abs(v * 2.0 - 1.0);

	// Grazing-angle fade eliminates visible flat paper-cardboard edge seams on crossed planes!
	float view_facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float grazing_fade = trail_mode == 3
		? smoothstep(0.05, 0.24, view_facing)
		: smoothstep(0.16, 0.54, view_facing);

	float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);

	float alpha = 0.0;
	vec3 col = primary_color.rgb;

	if (trail_mode == 3) {
		// FLAWLESS CRESCENT BLADE WAVE: razor-sharp bright leading arc + noisy dark-gold trailing shear
		float arc_fade = sin(clamp(u, 0.0, 1.0) * 3.14159265);
		float n_shear = vfx_fbm2(vec2(u * 8.0, v * 5.0 - t * 6.5));
		float leading_edge = smoothstep(0.72, 0.98, v) * (1.0 - smoothstep(0.985, 1.0, v));
		float blade_body = smoothstep(0.14 + n_shear * 0.36, 0.88, v);
		float gold_filigree = smoothstep(0.55, 0.92, sin(u * 26.0 - t * 8.0 + n_shear * 4.0) * 0.5 + 0.5);
		float mask = arc_fade * clamp(blade_body * 0.72 + leading_edge * 1.15, 0.0, 1.25);
		float heat = clamp(leading_edge * 0.95 + gold_filigree * 0.35 + v * 0.30, 0.0, 1.0);
		col = vfx_thermal_shift_ramp(heat, primary_color.rgb * 0.18, primary_color.rgb, mix(primary_color.rgb, core_color.rgb, 0.55), core_color.rgb, mix(2.2, 3.0, surge));
		alpha = clamp(mask * grazing_fade * depth_soft * mix(0.86, 1.0, surge), 0.0, 1.0);
	} else if (trail_mode == 4) {
		// CROWN PRISM / SNIPER TETHER: braided crystalline energy filaments with traveling pulses
		float wave = sin(u * 20.0 - t * 7.5);
		float n_tear = vfx_fbm2(vec2(u * 7.5 - t * 5.0, v * 5.0));
		float strand_a = 1.0 - smoothstep(0.0, 0.28, abs((v * 2.0 - 1.0) - wave * 0.30));
		float strand_b = 1.0 - smoothstep(0.0, 0.28, abs((v * 2.0 - 1.0) + wave * 0.30));
		float core_beam = 1.0 - smoothstep(0.0, 0.22, center_d);
		float pulse = 0.55 + 0.45 * sin(u * 14.0 - t * 11.0);
		float ends = smoothstep(0.0, 0.06, u) * smoothstep(1.0, 0.92, u);
		float edge_tear = smoothstep(0.24, 0.78, (1.0 - center_d) + (n_tear - 0.5) * 0.36);
		float power = (core_beam * 0.90 + max(strand_a, strand_b) * (0.62 + 0.42 * pulse)) * ends * edge_tear;
		col = mix(primary_color.rgb, core_color.rgb, clamp(core_beam * 0.80 + pulse * 0.25, 0.0, 1.0)) * mix(1.65, 2.4, surge);
		alpha = clamp(power * grazing_fade * depth_soft * mix(0.76, 0.96, surge), 0.0, 1.0);
	} else {
		// Directional projectile trails (Sorrow mist / Sloth silk / Wrath embers)
		float flow_speed = trail_mode == 1 ? 2.4 : (trail_mode == 2 ? 7.5 : 5.2);
		float n1 = vfx_fbm2(vec2(u * 5.2 - t * flow_speed, v * 4.4 + time_offset));
		float n2 = vfx_vnoise2(vec2(u * 15.0 - t * flow_speed * 1.7, v * 10.5));
		float n_edge = vfx_fbm2(vec2(u * 9.0 - t * flow_speed * 1.25, v * 7.5 - time_offset));

		float taper = pow(clamp(1.0 - u, 0.0, 1.0), mix(1.40, 1.0, surge));
		float head_in = smoothstep(0.0, 0.06, u);
		float width_profile = mix(0.82, 0.16, u);
		// Strong edge tearing so ribbon borders shred organically into vapor/ember wisps.
		float tear_offset = (n1 - 0.5) * mix(0.55, 0.74, surge) + (n_edge - 0.5) * 0.34;
		float edge_erode = 1.0 - smoothstep(width_profile * 0.18, width_profile, center_d + tear_offset);
		float spine = (1.0 - smoothstep(0.0, 0.24 * (1.0 - u * 0.65), center_d)) * taper;

		float detail = 0.0;
		if (trail_mode == 0) {
			detail = smoothstep(0.64, 0.90, n2) * taper * (0.65 + 0.6 * surge);
		} else if (trail_mode == 1) {
			float thread = 1.0 - smoothstep(0.0, 0.13, abs(sin((v * 3.2 + n1 * 0.75) * 6.2831)));
			detail = thread * taper * (0.72 + 0.5 * surge);
		} else {
			detail = smoothstep(0.58, 0.86, n2) * taper * (1.05 + 0.7 * surge);
		}

		float mask = head_in * clamp(edge_erode * taper * 0.78 + spine * 0.88 + detail * 0.68, 0.0, 1.25);
		float heat = clamp(spine * 0.88 + detail * 0.55 + (1.0 - u) * 0.28, 0.0, 1.0);
		col = vfx_thermal_shift_ramp(
			heat,
			primary_color.rgb * 0.15,
			primary_color.rgb,
			mix(primary_color.rgb, core_color.rgb, 0.48),
			core_color.rgb,
			mix(1.75, 2.55, surge)
		);
		alpha = clamp(mask * grazing_fade * depth_soft * mix(0.72, 0.94, surge), 0.0, 1.0);
	}

	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = col;
	ALPHA = alpha;
}
