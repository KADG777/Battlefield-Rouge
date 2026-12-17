shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Velocity-Stretched Faceted Crystal Spark & Etched Flake Particle Shader.
// Designed for single-draw-call MultiMeshInstance3D (BoonVfxParticles):
//   INSTANCE_CUSTOM = vec4(life_t, phase, speed_norm, stretch_bias)
// Replaces bare StandardMaterial3D(SHADING_MODE_UNSHADED) linear-fade pyramids
// with velocity elongation, thermal hue-shift cooling, and noise-etched dissolution.

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform vec4 char_color : source_color = vec4(0.05, 0.025, 0.03, 1.0);
uniform vec4 outer_color : source_color = vec4(0.96, 0.32, 0.10, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.78, 0.24, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);
uniform float hdr_peak : hint_range(0.5, 6.0) = 3.2;
uniform float stretch_scale : hint_range(0.0, 4.0) = 1.65;
uniform float soft_distance : hint_range(0.0, 1.0) = 0.14;

varying vec4 v_custom;
varying vec3 v_local;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	vec3 p = VERTEX;
	float speed_norm = clamp(v_custom.z, 0.0, 2.5);
	float stretch = 1.0 + speed_norm * stretch_scale * max(v_custom.w, 0.25);
	// Local +Y is aligned to particle velocity in BoonVfxParticles._sync_instances().
	p.y *= stretch;
	// Slight radial pinching when fast so streaks read like sharp sparks/crystal needles.
	float pinch = mix(1.0, 0.52, clamp(speed_norm * 0.55, 0.0, 1.0));
	p.xz *= pinch;
	VERTEX = p;
	v_local = p;
}

void fragment() {
	float life_t = clamp(v_custom.x, 0.0, 1.0);
	float phase = v_custom.y;
	float speed_norm = clamp(v_custom.z, 0.0, 2.5);

	// Procedural noise-etched dissolution (no uniform linear opacity fade!)
	float n = vfx_fbm3(v_local.xy * 6.5 + vec2(phase * 3.1, v_local.z * 5.5 - life_t * 3.2));
	float dissolve_cut = smoothstep(0.18, 0.98, life_t) * 0.92;
	float etch_mask = smoothstep(dissolve_cut - 0.14, dissolve_cut + 0.12, n + (1.0 - abs(UV.y * 2.0 - 1.0)) * 0.24);
	if (etch_mask < 0.02) {
		discard;
	}

	// Faceted center spine + leading tip heat bias
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.0);
	float tip_hot = smoothstep(0.0, 0.85, UV.y);

	// Thermal shift cooling over particle lifetime (white-hot -> mid -> outer -> dark char)
	float heat = clamp(
		(1.0 - life_t * 0.95) * (0.68 + 0.32 * tip_hot)
		+ speed_norm * 0.12
		+ (1.0 - fres) * 0.14,
		0.0, 1.0
	);
	vec3 rgb = vfx_thermal_shift_ramp(heat, char_color.rgb, outer_color.rgb, mid_color.rgb, core_color.rgb, hdr_peak);

	// Glowing incandescent rim right on the eroding dissolution boundary
	float etch_rim = (1.0 - smoothstep(0.0, 0.16, abs(n - dissolve_cut))) * step(0.15, life_t);
	rgb += mid_color.rgb * (etch_rim * 0.95);

	float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance);
	float life_fade = smoothstep(1.0, 0.78, life_t);

	ALBEDO = rgb;
	ALPHA = clamp(etch_mask * life_fade * depth_soft * (0.82 + fres * 0.18), 0.0, 0.98);
	if (ALPHA < 0.01) {
		discard;
	}
}
