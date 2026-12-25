shader_type spatial;
render_mode world_vertex_coords, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/materials/crystal_optics.gdshaderinc"
#include "res://actors/player/shaders/crystal_fissure.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.8, 0.81, 0.83, 1.0);
uniform vec4 emission_color : source_color = vec4(0.3, 0.31, 0.33, 1.0);
uniform float emission_strength = 0.16;
uniform vec4 rim_color : source_color = vec4(0.92, 0.95, 1.0, 1.0);
uniform float rim_strength = 0.45;
uniform float rim_power = 2.6;
uniform vec4 spec_color : source_color = vec4(1.0);
uniform float specular_amount = 0.95;
uniform float roughness_value = 0.06;
uniform float inner_glow = 0.12;
uniform int fracture_level : hint_range(0, 4) = 0;
uniform int body_part = 0; // 1 left forearm, 2 torso, 3 other arm, 0 remaining body.
uniform mat4 rest_from_world;
uniform vec3 wrist_position = vec3(-0.680741, 1.5629, 0.051034);
varying vec3 rest_position;

void vertex() {
	// Forward+ skins before vertex(). Pose inverse maps world coordinates back to anatomy.
	rest_position = (rest_from_world * vec4(VERTEX, 1.0)).xyz;
	if (fracture_level >= 3 && body_part == 2) {
		// The asset has ONE torso shard. Offset selected original flat facets,
		// without fabricating chest pieces or changing the source triangulation.
		vec3 n = normalize(mat3(rest_from_world) * NORMAL);
		float chosen = step(0.48, n.x);
		VERTEX += NORMAL * chosen * (fracture_level == 3 ? 0.0017 : 0.0030);
	}
}

void fragment() {
	CrystalSurface crystal = evaluate_crystal(
		VERTEX, NORMAL, VIEW, INV_VIEW_MATRIX, rest_position, base_color.rgb,
		emission_color.rgb, emission_strength, rim_color.rgb, rim_strength,
		rim_power, spec_color.rgb, specular_amount, roughness_value, inner_glow, 1.0
	);
	float region = 0.0;
	if (fracture_level == 1 && body_part == 1) {
		region = 1.0 - smoothstep(0.065, 0.095, distance(rest_position, wrist_position));
	}
	if (fracture_level == 2) {
		if (body_part == 1) {
			region = 1.0 - smoothstep(wrist_position.x + 0.05, wrist_position.x + 0.13, rest_position.x);
		}
		if (body_part == 2) { region = smoothstep(1.32, 1.43, rest_position.y); }
	}
	if (fracture_level == 3 && body_part > 0) { region = 1.0; }
	if (fracture_level >= 4) { region = 1.0; }

	float level_f = float(fracture_level);
	vec3 r_in_rest = normalize(mat3(rest_from_world) * crystal.refract_world);
	vec2 f0 = eval_crystal_fissure(rest_position, level_f, region);
	vec2 f1 = eval_crystal_fissure(rest_position + r_in_rest * 0.0028, level_f, region);
	vec2 f2 = eval_crystal_fissure(rest_position + r_in_rest * 0.0062, level_f, region);

	float surface_cut = f0.x;
	float internal_sheet = clamp(f1.x * 0.62 + f2.x * 0.34, 0.0, 1.0) * (1.0 - surface_cut);
	float internal_tir = clamp(f0.y * 0.80 + f1.y * 0.70 + f2.y * 0.45, 0.0, 1.0) * (1.0 - surface_cut);

	vec3 sheet_shadow = mix(crystal.emission, crystal.emission * vec3(0.22, 0.28, 0.38), internal_sheet * 0.85);
	vec3 cracked_emission = sheet_shadow
		+ vec3(0.92, 0.97, 1.0) * internal_tir * (0.38 + 0.90 * crystal.surf_spec + 0.45 * crystal.fresnel);

	NORMAL = crystal.normal;
	ALBEDO = mix(crystal.albedo, vec3(0.004, 0.006, 0.010), surface_cut);
	ROUGHNESS = mix(crystal.roughness, 0.72, surface_cut);
	SPECULAR = mix(crystal.specular, 0.12, surface_cut);
	METALLIC = mix(crystal.metallic, 0.0, surface_cut);
	CLEARCOAT = mix(crystal.clearcoat, 0.0, surface_cut);
	CLEARCOAT_ROUGHNESS = mix(crystal.clearcoat_roughness, 0.80, surface_cut);
	EMISSION = cracked_emission * (1.0 - surface_cut * 0.94);
}
