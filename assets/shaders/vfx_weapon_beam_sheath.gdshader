shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "res://assets/shaders/vfx_weapon_common.gdshaderinc"

// Outer dark-edge absorption & thermal refraction disturbance sheath for the laser beam.
// Wraps the additive white-hot spine in a subtle dark obsidian-char rim + heat shimmer warp
// so the beam never reads as a uniform glowing fluorescent tube.
uniform vec4 cold_absorb : source_color = vec4(0.012, 0.036, 0.14, 1.0);
uniform vec4 hot_absorb : source_color = vec4(0.14, 0.018, 0.008, 1.0);
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float beam_length : hint_range(0.1, 120.0) = 16.0;
uniform float refraction_strength : hint_range(0.0, 0.025) = 0.0085;
uniform float absorb_opacity : hint_range(0.0, 0.65) = 0.40;
uniform float soft_distance : hint_range(0.0, 1.5) = 0.28;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

void fragment() {
	float along = UV.y;
	float dist_m = along * beam_length;
	float view_dot = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float end_fade = smoothstep(0.0, 0.04, along) * smoothstep(1.0, 0.975, along);

	float h = clamp(heat, 0.0, 1.0);
	float flow = mix(7.0, 15.0, h);
	float n1 = vfx_fbm(vec2(UV.x * 5.0 + TIME * 0.7, dist_m * 1.45 - TIME * flow));
	float n2 = vfx_fbm(vec2(UV.x * 9.5 - TIME * 1.1, dist_m * 2.6 - TIME * flow * 1.35));

	// Hollow center so the incandescent core stays crisp; concentrate dark absorption & warp on outer edge
	float edge_band = smoothstep(0.18, 0.62, 1.0 - view_dot) * smoothstep(0.02, 0.24, view_dot);
	float wisp_erode = smoothstep(0.28, 0.78, n1 * 0.62 + n2 * 0.38);

	vec2 refract_off = vec2(n1 - 0.5, n2 - 0.5) * refraction_strength * edge_band * (0.75 + 0.55 * h);
	vec3 bg = texture(screen_tex, clamp(SCREEN_UV + refract_off, vec2(0.002), vec2(0.998))).rgb;
	vec3 absorb_col = mix(cold_absorb.rgb, hot_absorb.rgb, smoothstep(0.15, 0.92, h));

	float depth_fade = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float alpha = clamp(edge_band * wisp_erode * absorb_opacity * end_fade * depth_fade * COLOR.a, 0.0, 0.55);

	ALBEDO = mix(bg * 0.52, absorb_col, 0.68);
	ALPHA = alpha;
}
