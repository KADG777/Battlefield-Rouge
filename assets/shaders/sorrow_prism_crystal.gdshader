shader_type spatial;
render_mode depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Sorrow S2 Sunken Prism Crystal Shader (Deep Sapphire-Obsidian Monolith & Tear-Prism)
// Faceted volcanic sapphire-obsidian crystal with quantized internal cleavage planes,
// smooth vertical mineral depth gradient (zero zebra banding, zero white-hot blowout).

#include "res://assets/materials/crystal_optics.gdshaderinc"

uniform vec4 crystal_albedo : source_color = vec4(0.012, 0.024, 0.052, 1.0);
uniform vec4 inner_color : source_color = vec4(0.05, 0.16, 0.34, 1.0);
uniform vec4 glint_color : source_color = vec4(0.48, 0.74, 0.96, 1.0);
uniform vec4 rim_accent : source_color = vec4(0.36, 0.62, 0.88, 1.0);
uniform float water_level = 0.14;
uniform float inner_energy : hint_range(0.0, 1.5) = 0.42;
uniform float facet_edge_glow : hint_range(0.0, 1.0) = 0.22;

varying vec3 v_world_pos;

float prism_studio(vec3 d) {
	float top = smoothstep(0.58, 0.76, d.y) * 0.65;
	float key = pow(max(dot(d, normalize(vec3(-0.65, 0.48, -0.58))), 0.0), 24.0) * 1.15;
	float side_l = pow(max(dot(d, normalize(vec3(-0.84, 0.18, 0.50))), 0.0), 18.0) * 0.85;
	float side_r = pow(max(dot(d, normalize(vec3(0.76, -0.14, -0.62))), 0.0), 20.0) * 0.75;
	float horizon_blade = smoothstep(0.01, 0.07, d.y) * (1.0 - smoothstep(0.09, 0.17, d.y)) * 0.55;
	return min(top + key + side_l + side_r + horizon_blade, 1.35);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = flat_facet_normal(VERTEX, NORMAL);
	NORMAL = n;

	float ndv = clamp(dot(n, VIEW), 0.0, 1.0);
	vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 v_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 r_out = reflect(-v_world, n_world);
	vec3 r_in = refract(-v_world, n_world, 1.0 / 1.56);
	vec3 back_n = quantize_crystal_plane(-r_in - n_world * 0.34);
	vec3 r_tir = reflect(r_in, back_n);

	// Diagonal crystalline internal fracture planes (clean, non-periodic mineral veining)
	float diag_vein = abs(sin(dot(v_world_pos, vec3(0.42, 0.28, -0.37)) + r_in.x * 2.4));
	float internal_vein = pow(1.0 - diag_vein, 5.0) * 0.45;

	float h_water = v_world_pos.y - water_level;
	float wet_base = 1.0 - smoothstep(-0.1, 0.95, h_water);
	float alt_glow = smoothstep(1.5, 14.0, h_water);

	float fresnel = 0.06 + 0.94 * pow(1.0 - ndv, 3.8);
	float surf_spec = prism_studio(r_out);
	float inner_spec = prism_studio(r_tir);

	ALBEDO = mix(crystal_albedo.rgb, crystal_albedo.rgb * 0.45, wet_base);
	METALLIC = 0.22;
	ROUGHNESS = mix(0.11, 0.05, wet_base);
	SPECULAR = 0.72;
	CLEARCOAT = 0.52;
	CLEARCOAT_ROUGHNESS = 0.06;

	vec3 inner_depth = inner_color.rgb * (0.20 + inner_spec * 0.65 + internal_vein) * inner_energy * (0.55 + 0.55 * alt_glow);
	vec3 glass_flash = glint_color.rgb * surf_spec * (0.04 + fresnel * 0.32) * inner_energy;
	vec3 edge_sheen = rim_accent.rgb * pow(1.0 - ndv, 3.6) * facet_edge_glow;

	// Soft-clamp emission so no crystal facet ever blows out to white under AgX bloom
	EMISSION = min(inner_depth + glass_flash + edge_sheen, vec3(0.55, 0.82, 1.10));
}
