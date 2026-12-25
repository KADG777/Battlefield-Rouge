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
uniform vec4 accent : source_color = vec4(1.0, 0.62, 0.12, 1.0);
uniform float crack_level : hint_range(1.0, 4.0) = 4.0;
uniform float restored : hint_range(0.0, 1.0) = 1.0;
uniform float visual_time = 0.0;
uniform bool reduced_motion = false;
uniform mat4 rest_from_world;
varying vec3 rest_position;

void vertex() {
	// Forward+ skins before vertex(). Pose inverse maps world coordinates back to anatomy.
	rest_position = (rest_from_world * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	CrystalSurface crystal = evaluate_crystal(
		VERTEX, NORMAL, VIEW, INV_VIEW_MATRIX, rest_position,
		base_color.rgb, emission_color.rgb, emission_strength,
		rim_color.rgb, rim_strength, rim_power, spec_color.rgb,
		specular_amount, roughness_value, inner_glow, 1.0
	);

	float level_f = max(crack_level, 1.0);
	vec3 r_in_rest = normalize(mat3(rest_from_world) * crystal.refract_world);
	vec2 f0 = eval_crystal_fissure(rest_position, level_f, 1.0);
	vec2 f1 = eval_crystal_fissure(rest_position + r_in_rest * 0.0028, level_f, 1.0);
	vec2 f2 = eval_crystal_fissure(rest_position + r_in_rest * 0.0062, level_f, 1.0);

	float surface_cut = f0.x;
	float internal_sheet = clamp(f1.x * 0.62 + f2.x * 0.34, 0.0, 1.0) * (1.0 - surface_cut);
	float internal_tir = clamp(f0.y * 0.80 + f1.y * 0.70 + f2.y * 0.45, 0.0, 1.0) * (1.0 - surface_cut);

	float clock = reduced_motion ? 0.0 : visual_time;
	float flow = 0.5 + 0.5 * sin(dot(rest_position, vec3(9.0, 14.0, 7.0)) - clock * 0.65);
	float breath = 0.94 + 0.06 * sin(clock * 0.55);
	float node = pow(max(sin(dot(rest_position, vec3(37.0, 51.0, 29.0))), 0.0), 24.0);

	vec3 dark_cut = vec3(0.004, 0.006, 0.010);
	vec3 gold_cut = mix(vec3(0.24, 0.165, 0.055), vec3(0.46, 0.33, 0.115), flow * 0.45);
	vec3 cut_albedo = mix(dark_cut, gold_cut, restored);
	float cut_metallic = mix(0.0, 0.88, restored);
	float cut_roughness = mix(0.72, 0.24, restored);
	float cut_specular = mix(0.12, 0.62, restored);
	float cut_clearcoat = mix(0.0, 0.18, restored);
	float cut_clearcoat_rough = mix(0.80, 0.22, restored);

	vec3 sheet_tint = mix(vec3(0.22, 0.28, 0.38), vec3(0.56, 0.44, 0.24), restored);
	vec3 sheet_shadow = mix(crystal.emission, crystal.emission * sheet_tint, internal_sheet * 0.85);
	vec3 tir_tint = mix(vec3(0.92, 0.97, 1.0), vec3(1.0, 0.90, 0.68), restored * 0.75);
	vec3 cracked_emission = sheet_shadow
		+ tir_tint * internal_tir * (0.38 + 0.90 * crystal.surf_spec + 0.45 * crystal.fresnel);

	vec3 gold_glow = (vec3(0.18, 0.125, 0.036) * (0.74 + flow * 0.26) * breath
		+ accent.rgb * node * 0.16) * restored;
	vec3 cut_emission = mix(cracked_emission * 0.06, gold_glow, restored);

	NORMAL = crystal.normal;
	ALBEDO = mix(crystal.albedo, cut_albedo, surface_cut);
	ROUGHNESS = mix(crystal.roughness, cut_roughness, surface_cut);
	SPECULAR = mix(crystal.specular, cut_specular, surface_cut);
	METALLIC = mix(crystal.metallic, cut_metallic, surface_cut);
	CLEARCOAT = mix(crystal.clearcoat, cut_clearcoat, surface_cut);
	CLEARCOAT_ROUGHNESS = mix(crystal.clearcoat_roughness, cut_clearcoat_rough, surface_cut);
	EMISSION = mix(cracked_emission, cut_emission, surface_cut);
}
