shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;

#include "res://assets/shaders/vfx_weapon_common.gdshaderinc"

// 2A: Obsidian Soot Wisp & Crystalline Ash Shader (Mind Freak x Valorant Reaver).
// Provides a true dark-anchor (V < 0.20) alpha-blended contrast layer behind
// additive HDR flashes, with Reverse-Z soft particles, noise-eroded dissolution,
// and real scene/point-light edge rim transmission (rim_lit).
// Hard crosshair-readability ceiling: final opacity is strictly <= 0.48.

const float MAX_SOOT_OPACITY = 0.48;

uniform vec4 soot_color : source_color = vec4(0.024, 0.026, 0.034, 1.0);
uniform vec4 ash_color : source_color = vec4(0.11, 0.115, 0.135, 1.0);
uniform vec4 rim_color : source_color = vec4(0.92, 0.62, 0.34, 1.0);
uniform vec4 ember_color : source_color = vec4(1.0, 0.66, 0.24, 1.0);
uniform float opacity : hint_range(0.0, 0.48) = 0.42;
uniform float progress : hint_range(0.0, 1.0) = 0.15;
uniform float seed_phase : hint_range(0.0, 64.0) = 0.0;
uniform float noise_scale : hint_range(1.0, 10.0) = 3.2;
uniform float rim_transmit : hint_range(0.0, 2.5) = 1.35;
uniform float ember_strength : hint_range(0.0, 1.5) = 0.22;
uniform float soft_distance : hint_range(0.0, 2.5) = 0.35;
uniform bool billboard = true;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

void vertex() {
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			MAIN_CAM_INV_VIEW_MATRIX[0],
			MAIN_CAM_INV_VIEW_MATRIX[1],
			MAIN_CAM_INV_VIEW_MATRIX[2],
			MODEL_MATRIX[3]
		);
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		float sz = length(MODEL_MATRIX[2].xyz);
		MODELVIEW_MATRIX[0] *= sx;
		MODELVIEW_MATRIX[1] *= sy;
		MODELVIEW_MATRIX[2] *= sz;
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = clamp(progress, 0.0, 1.0);

	// Dual-frequency curl-warped obsidian wisp & fractured ash filaments
	vec2 drift = vec2(sin(seed_phase * 1.37) * 0.28, -t * 1.35);
	float n_warp = vfx_fbm(p * (noise_scale * 0.72) + vec2(seed_phase, seed_phase * 0.61) + drift * 0.65);
	vec2 q = p + vec2(n_warp - 0.5, vfx_fbm(p * 2.4 - drift) - 0.5) * 0.42;
	float n_lo = vfx_fbm(q * noise_scale + vec2(seed_phase * 1.1, -t * 1.15));
	float n_hi = vfx_fbm(q * (noise_scale * 2.35) + vec2(-seed_phase * 0.8, -t * 1.95));
	float ash_ridge = pow(vfx_ridged(q * (noise_scale * 2.8) + vec2(seed_phase * 1.7, -t * 2.1)), 3.4);

	// Organic wispy silhouette eroded by noise as progress advances (never linear circular fade)
	float radial_env = smoothstep(0.96, 0.14, r + (n_lo - 0.5) * 0.32);
	float density_field = n_lo * 0.58 + n_hi * 0.30 + ash_ridge * 0.22 + (1.0 - r) * 0.34;
	float dissolve_cut = 0.26 + t * 0.64;
	float erode_mask = smoothstep(dissolve_cut - 0.16, dissolve_cut + 0.22, density_field);
	float life_env = smoothstep(0.0, 0.05, t + 0.04) * smoothstep(1.0, 0.72, t);

	// Billowing pseudo-normal in view space so DirectionalLight3D & muzzle OmniLight3D sculpt the wisp
	vec3 puff_n = normalize(vec3(
		p.x * 0.65 + (n_hi - 0.5) * 0.55,
		-p.y * 0.65 + (n_lo - 0.5) * 0.55,
		sqrt(max(0.14, 1.0 - clamp(dot(p, p), 0.0, 1.0) * 0.55))
	));
	NORMAL = puff_n;

	// Deep matte obsidian soot core (V < 0.20) with subtle mineral ash variation on thinner wisps
	float thin_edge = clamp((1.0 - erode_mask * 0.55) * 0.5 + ash_ridge * 0.65, 0.0, 1.0);
	vec3 base_soot = mix(soot_color.rgb, ash_color.rgb, clamp(thin_edge * 0.65 + n_hi * 0.25, 0.0, 1.0));
	// Keep soot anchor strictly dark (never washed out pale grey)
	ALBEDO = min(base_soot * COLOR.rgb, vec3(0.19));
	ROUGHNESS = 0.96;
	METALLIC = 0.0;

	// Subtle crystalline ash glint right after ignition (fades rapidly before mid-life)
	float ember_fade = pow(clamp(1.0 - t * 2.4, 0.0, 1.0), 1.8);
	float ash_fleck = smoothstep(0.55, 0.92, ash_ridge) * radial_env * erode_mask;
	EMISSION = ember_color.rgb * (ash_fleck * ember_strength * ember_fade);

	float depth_fade = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float raw_alpha = radial_env * erode_mask * life_env * min(opacity, MAX_SOOT_OPACITY) * depth_fade * COLOR.a;
	ALPHA = clamp(raw_alpha, 0.0, MAX_SOOT_OPACITY);
}

void light() {
	// Soft wrap-diffuse self-shadowing + translucent edge rim-transmission from sun & muzzle lights
	float ndl = dot(NORMAL, LIGHT);
	float wrap_diff = clamp((ndl + 0.35) / 1.35, 0.0, 1.0);
	float back_scatter = pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 2.4) * 0.45;
	float rim_factor = pow(clamp(1.0 - abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.75);
	float rim_lit = (back_scatter + rim_factor * (0.25 + 0.75 * wrap_diff)) * rim_transmit;
	vec3 lit_rgb = (ALBEDO * (0.35 + 0.65 * wrap_diff) + rim_color.rgb * rim_lit * 0.32);
	DIFFUSE_LIGHT += lit_rgb * ATTENUATION * LIGHT_COLOR / PI;
}
