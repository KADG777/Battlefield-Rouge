shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Sorrow Breaking Wave Crest Ribbon & Pulse Surge Tidal Arc Shader (Hades II Ink Base)
// Seamless 360-degree periodic ring wrap (is_fan = 0.0) OR organic soft-tapered fan (is_fan = 1.0).
// Deep pelagic obsidian ink lower trough + razor HDR thermal crest lip + Reverse-Z depth soft fade.
// Preserves PR #461 sightline alpha caps for Sorrow three-tear burst readability.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float is_fan : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform vec4 deep_color : source_color = vec4(0.008, 0.045, 0.12, 1.0);
uniform vec4 mid_color : source_color = vec4(0.08, 0.56, 0.90, 1.0);
uniform vec4 crest_silver : source_color = vec4(0.92, 0.99, 1.0, 1.0);
uniform float curl_strength : hint_range(0.0, 1.0) = 0.26;
uniform float intensity : hint_range(0.0, 3.0) = 1.15;
uniform float alpha_scale : hint_range(0.0, 1.5) = 1.0;
uniform float soft_distance : hint_range(0.0, 1.5) = 0.22;

void vertex() {
	float t = TIME * 2.1 + time_offset;
	float tip = pow(UV.y, 1.65);
	// Exact integer multiples of VFX_TAU so UV.x=0 and UV.x=1 join seamlessly with zero step.
	float a = UV.x * VFX_TAU;
	float ripple = sin(a * 3.0 + t * 2.0) * 0.55 + cos(a * 5.0 - t * 1.5) * 0.45;
	float height_var = 0.78 + 0.30 * sin(a * 2.0 + time_offset + progress * 2.8);
	VERTEX.y *= height_var * (1.0 - progress * 0.40);
	VERTEX += NORMAL * (tip * curl_strength * (0.65 + 0.35 * ripple));
}

void fragment() {
	float t = TIME * 1.6 + time_offset;

	float a = UV.x * VFX_TAU;
	vec2 ring_uv = vec2(cos(a), sin(a)) * 2.4 + vec2(0.0, UV.y * 3.0 - t * 1.1 - progress * 1.7);
	vec2 fan_uv = vec2(UV.x * 5.2, UV.y * 3.2 - t * 1.15 - progress * 1.7);
	vec2 flow_uv = mix(ring_uv, fan_uv, is_fan);

	float n_main = vfx_fbm4(flow_uv);
	float n_foam = vfx_fbm3(flow_uv * 2.3 + vec2(4.1, -t * 1.3));
	vec2 caust = vfx_voronoi_caustics(flow_uv * 1.35, t * 1.2);

	float dissolve_thresh = mix(0.14, 0.78, pow(progress, 1.35)) + pow(UV.y, 1.45) * 0.22;
	float body_density = n_main * 0.68 + n_foam * 0.38 + (1.0 - UV.y) * 0.32;
	float mask = smoothstep(dissolve_thresh - 0.14, dissolve_thresh + 0.16, body_density);

	float fan_side = mix(1.0,
		smoothstep(0.0, 0.20 + (n_main - 0.5) * 0.12, UV.x)
		* smoothstep(1.0, 0.80 - (n_foam - 0.5) * 0.12, UV.x),
		is_fan);
	float v_fade = smoothstep(0.0, 0.16, UV.y) * smoothstep(1.0, 0.74 - n_foam * 0.18, UV.y);
	float life_fade = smoothstep(1.0, 0.48, progress) * smoothstep(0.0, 0.05, progress);

	float lip_band = smoothstep(0.48, 0.88, UV.y + (n_foam - 0.5) * 0.26);
	float fres = vfx_fresnel(NORMAL, VIEW, 2.5);

	vec2 refract_off = vec2(n_main - 0.5, n_foam - 0.5) * 0.016 * mix(1.0, 1.35, style_mode) * v_fade;
	vec3 bg = vfx_refract_screen(screen_tex, SCREEN_UV, refract_off, mix(0.04, 0.32, style_mode));

	float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float contact_rim = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, 0.20, 1.7);

	// Hades II deep obsidian-pelagic ink base contrasting with sharp HDR crest lip.
	vec3 ink_trough = mix(deep_color.rgb * 0.35 + vec3(0.004, 0.012, 0.028), bg * vec3(0.14, 0.24, 0.36), 0.26);
	float crest_heat = clamp(lip_band * (0.65 + 0.45 * n_foam) + caust.x * 0.50 + fres * 0.45 + contact_rim * 0.75, 0.0, 1.0);
	vec3 thermal_crest = vfx_thermal_shift_ramp(
		crest_heat,
		deep_color.rgb * 0.45,
		mid_color.rgb * 0.85,
		mid_color.rgb * 1.18,
		crest_silver.rgb,
		mix(2.6, 3.4, style_mode)
	);

	vec3 ba_col = mix(ink_trough, thermal_crest, clamp(crest_heat * 1.1, 0.0, 1.0))
		+ crest_silver.rgb * (contact_rim * 0.85);

	vec3 prism = vfx_prism_spectrum(UV.x * 1.5 + UV.y * 0.65 - t * 0.32);
	vec3 bb_col = mix(ba_col, ink_trough + mix(thermal_crest, prism * 2.2, 0.38) * clamp(crest_heat * 1.15, 0.0, 1.3), 0.48);

	ALBEDO = mix(ba_col, bb_col, style_mode) * intensity;
	float edge_weight = mix(0.36 + 0.46 * max(fres, lip_band), 1.0, is_fan);
	float max_a = mix(0.60, 0.78, is_fan);
	ALPHA = clamp(mask * v_fade * fan_side * life_fade * edge_weight * max(depth_soft, contact_rim * 0.85) * mix(0.76, 0.84, style_mode) * alpha_scale, 0.0, max_a);
	if (ALPHA < 0.02) {
		discard;
	}
}
