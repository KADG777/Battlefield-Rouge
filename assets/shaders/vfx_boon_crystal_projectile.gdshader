shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Faceted Obsidian-Crystal Projectile & Spire Shader
// Used by SorrowWaterBlade, WrathPulseShrapnel, WrathEmbers, WrathTraits spikes,
// FearPulseShuttle, FearHomingCrystal, SlothAmberOrb, and DualBoon spires.
// Combines dark specular obsidian shell, animated Voronoi fissure veins,
// grazing Fresnel rim glow, and dual-preset style grading.

uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform vec4 obsidian_color : source_color = vec4(0.02, 0.024, 0.036, 1.0);
uniform vec4 vein_color : source_color = vec4(0.18, 0.76, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.82, 0.96, 1.0, 1.0);
uniform float vein_scale : hint_range(1.0, 14.0) = 5.5;
uniform float vein_width : hint_range(0.05, 0.65) = 0.24;
uniform float emission_strength : hint_range(0.0, 6.0) = 2.4;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.22;
uniform float roughness_val : hint_range(0.05, 0.9) = 0.16;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float t = TIME * 1.45 + time_offset;
	vec2 tri_uv = local_pos.xy * vein_scale + local_pos.zy * (vein_scale * 0.65);

	// Dual Voronoi fissure network + organic FBM energy flow.
	vec2 crk1 = vfx_voronoi_caustics(tri_uv + vec2(0.0, -t * 0.55), t * 0.85);
	float flow = vfx_fbm3(tri_uv * 0.85 + vec2(t * 0.35, -t * 0.65));

	// Dissolve erosion if fading out.
	if (dissolve > 0.001) {
		float d_noise = flow * 0.7 + crk1.y * 0.3;
		if (d_noise < dissolve) {
			discard;
		}
	}

	float vein = smoothstep(1.0 - vein_width, 1.0, crk1.x * (0.72 + 0.45 * flow));
	float core_heat = pow(clamp(1.0 - crk1.y, 0.0, 1.0), 2.4) * (0.45 + 0.55 * flow);
	float fres = vfx_fresnel(NORMAL, VIEW, mix(2.8, 2.0, style_mode));

	// Subtle dissolve glowing edge.
	float d_edge = dissolve > 0.001
		? smoothstep(dissolve + 0.12, dissolve, flow * 0.7 + crk1.y * 0.3)
		: 0.0;

	// B-A: Physical obsidian facets with incandescent internal fissures & crisp rim glint.
	vec3 ba_emit = vein_color.rgb * (vein * 1.35 + core_heat * 0.45 + d_edge * 2.0)
		+ rim_color.rgb * (fres * 1.05 + vein * fres * 0.65);

	// B-B: High-contrast prismatic crystal with chromatic Fresnel dispersion & stronger core surge.
	vec3 prism = vfx_prism_spectrum(local_pos.y * 1.6 + local_pos.x * 1.1 - t * 0.45);
	vec3 bb_vein = mix(vein_color.rgb, prism, 0.40);
	vec3 bb_emit = bb_vein * (vein * 1.85 + core_heat * 0.85 + d_edge * 2.4)
		+ mix(rim_color.rgb, prism, 0.45) * (fres * 1.75);

	ALBEDO = mix(obsidian_color.rgb, obsidian_color.rgb * 1.35 + vein_color.rgb * 0.14, style_mode);
	METALLIC = metallic_val;
	ROUGHNESS = mix(roughness_val, max(0.06, roughness_val - 0.06), style_mode);
	SPECULAR = 0.68;
	CLEARCOAT = mix(0.65, 0.92, style_mode);
	CLEARCOAT_ROUGHNESS = 0.12;
	EMISSION = mix(ba_emit, bb_emit, style_mode) * emission_strength * mix(0.88, 1.25, style_mode);
}
