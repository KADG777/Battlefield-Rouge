shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

#include "res://assets/shaders/vfx_weapon_common.gdshaderinc"

// Multi-mode procedural impact flash, refracting shockwave ring, soft smoke/dust, and energy dome.
// burst_mode:
//   0 = High-energy HDR star flash (billboard/plane)
//   1 = Refracting crystal/energy shockwave ring (plane/disc)
//   2 = Soft volumetric smoke/dust puff (use with darker outer/mid colors)
//   3 = Fresnel crystalline energy dome / wave shell (3D sphere/octahedron without plastic fill!)
uniform vec4 char_color : source_color = vec4(0.18, 0.02, 0.012, 1.0);
uniform vec4 outer_color : source_color = vec4(0.32, 0.72, 1.0, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.78, 0.34, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.98, 0.94, 1.0);
uniform float hdr_peak : hint_range(0.5, 22.0) = 8.2;
uniform float burst_mode : hint_range(0.0, 3.0) = 0.0;
uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float ring_thickness : hint_range(0.02, 0.5) = 0.14;
uniform float noise_strength : hint_range(0.0, 2.0) = 0.75;
uniform float dispersion : hint_range(0.0, 0.2) = 0.045;
uniform float seed_phase : hint_range(0.0, 64.0) = 0.0;
uniform float opacity : hint_range(0.0, 2.0) = 1.0;
uniform float soft_distance : hint_range(0.0, 2.5) = 0.35;
uniform bool billboard = false;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

void vertex() {
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(normalize(cross(vec3(0.0, 1.0, 0.0), MAIN_CAM_INV_VIEW_MATRIX[2].xyz)), 0.0),
			vec4(0.0, 1.0, 0.0, 0.0),
			vec4(normalize(MAIN_CAM_INV_VIEW_MATRIX[2].xyz), 0.0),
			MODEL_MATRIX[3]
		);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			MAIN_CAM_INV_VIEW_MATRIX[0],
			MAIN_CAM_INV_VIEW_MATRIX[1],
			MAIN_CAM_INV_VIEW_MATRIX[2],
			MODEL_MATRIX[3]
		);
		// Preserve node scale when billboarding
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
	float ang = atan(p.y, p.x);
	float alpha = 0.0;
	float heat = 0.0;
	vec3 rgb = vec3(0.0);

	if (burst_mode < 0.5) {
		// Mode 0: Crisp 2-frame anisotropic star-flash + sharp radial spikes (no flat white blob!)
		float n = vfx_fbm(vec2(cos(ang) * 2.6 + seed_phase, sin(ang) * 2.6 + r * 3.4));
		float rays = pow(abs(cos(ang * 4.0 + seed_phase)), 8.5) * 0.78
			+ pow(abs(sin(ang * 6.0 - seed_phase * 0.7)), 11.0) * 0.52;
		float star = smoothstep(0.92, 0.06, r / max(0.22 + rays * 0.74 + n * 0.14, 0.08));
		float hot_core = exp(-r * r * 34.0);
		float fade = pow(clamp(1.0 - progress, 0.0, 1.0), 1.45);
		alpha = (hot_core * 1.12 + star * 0.62) * fade;
		float cool_mul = mix(1.0, 0.34, clamp(progress, 0.0, 1.0));
		heat = clamp((hot_core * 1.22 + star * pow(clamp(1.0 - r, 0.0, 1.0), 1.35) * 0.74) * cool_mul, 0.0, 1.0);
		rgb = vfx_thermal_shift_ramp(heat, char_color.rgb, outer_color.rgb, mid_color.rgb, core_color.rgb, hdr_peak);
	} else if (burst_mode < 1.5) {
		// Mode 1: Refracting shockwave ring with RGB chromatic prism edge & wispy noise breakup
		float n_rad = vfx_fbm(vec2(cos(ang) * 3.2 + seed_phase, sin(ang) * 3.2 - progress * 2.5));
		float n_fine = vfx_ridged(vec2(ang * 4.0 + seed_phase, r * 6.0 - progress * 4.0));
		float target_r = mix(0.16, 0.86, pow(progress, 0.65));
		float perturbed_r = r + (n_rad - 0.5) * 0.14 * noise_strength;
		float w = ring_thickness * mix(1.15, 0.42, progress);

		// Subtle prismatic RGB offset along radial ring edge
		float ring_r = exp(-pow((perturbed_r - (target_r + dispersion)) / max(w, 0.02), 2.0));
		float ring_g = exp(-pow((perturbed_r - target_r) / max(w, 0.02), 2.0));
		float ring_b = exp(-pow((perturbed_r - (target_r - dispersion)) / max(w, 0.02), 2.0));

		float erode = smoothstep(progress * 0.76 - 0.22, progress * 0.76 + 0.34, n_rad * 0.68 + n_fine * 0.48);
		float ring_avg = (ring_r + ring_g + ring_b) * 0.3333;
		float fade = smoothstep(1.0, 0.15, progress) * smoothstep(1.0, 0.86, r);
		alpha = ring_avg * (0.42 + 0.58 * erode) * fade;
		heat = clamp(ring_g * (0.72 + 0.35 * n_fine) * (1.0 - progress * 0.62), 0.0, 1.0);

		vec3 base_rgb = vfx_thermal_shift_ramp(heat, char_color.rgb, outer_color.rgb, mid_color.rgb, core_color.rgb, hdr_peak);
		vec3 prism_split = vec3(ring_r, ring_g, ring_b) * mix(outer_color.rgb, core_color.rgb, 0.45) * (hdr_peak * 0.36);
		rgb = base_rgb + prism_split * 0.38;
	} else if (burst_mode < 2.5) {
		// Mode 2: Soft turbulent dust/smoke wisp (subdued glow for gunpowder / stone dust)
		float n = vfx_fbm(p * 2.8 + vec2(seed_phase, -progress * 1.4));
		float mask = smoothstep(0.95, 0.12, r) * smoothstep(0.24 + progress * 0.45, 0.85, n + (1.0 - r) * 0.42);
		alpha = mask * smoothstep(1.0, 0.0, progress);
		rgb = mix(outer_color.rgb, mid_color.rgb, clamp(n, 0.0, 1.0)) * hdr_peak;
	} else {
		// Mode 3: Torn 3D energy shock dome — aggressive noise rips break up smooth bubble silhouette!
		float fres = vfx_fresnel(NORMAL, VIEW, 2.65);
		float n_rip = vfx_fbm(UV * 5.2 + vec2(TIME * 0.9 + seed_phase, -TIME * 1.4));
		float n_fine = vfx_fbm(UV * 11.0 - vec2(TIME * 1.6, seed_phase));
		float cracks = pow(vfx_ridged(UV * 7.2 + vec2(seed_phase, -TIME * 2.8)), 4.6);
		// Open-top & ragged noise breaches so it reads as a tearing kinetic wave, never a soap bubble
		float polar_cut = smoothstep(0.06, 0.38, UV.y) * smoothstep(0.96, 0.62, UV.y);
		float rip_threshold = 0.36 + progress * 0.55;
		float rip_mask = smoothstep(rip_threshold - 0.14, rip_threshold + 0.18, n_rip * 0.65 + n_fine * 0.35 + cracks * 0.38);
		float fade = smoothstep(1.0, 0.08, progress);
		alpha = (fres * 0.75 + cracks * 0.95) * rip_mask * polar_cut * fade;
		heat = clamp(fres * 0.55 + cracks * 0.85, 0.0, 1.0);
		rgb = vfx_hdr_ramp(heat, outer_color.rgb, mid_color.rgb, core_color.rgb, hdr_peak * 0.78);
	}

	float depth_fade = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float final_alpha = clamp(alpha * opacity * depth_fade * COLOR.a, 0.0, 1.0);

	ALBEDO = rgb * COLOR.rgb;
	ALPHA = final_alpha;
}
