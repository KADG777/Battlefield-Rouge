shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/vfx_weapon_common.gdshaderinc"

// Physical obsidian crystal shard / casing / projectile core PBR shader:
// ~80% deep mirror-faceted volcanic obsidian + sparse sharp glowing fracture veins + grazing prism edge.
uniform vec4 base_color : source_color = vec4(0.024, 0.030, 0.048, 1.0);
uniform vec4 rim_color : source_color = vec4(0.30, 0.78, 1.0, 1.0);
uniform vec4 vein_color : source_color = vec4(1.0, 0.72, 0.24, 1.0);
uniform float roughness_val : hint_range(0.04, 0.85) = 0.13;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.52;
uniform float rim_energy : hint_range(0.0, 10.0) = 2.4;
uniform float rim_power : hint_range(1.0, 7.0) = 3.1;
uniform float vein_energy : hint_range(0.0, 12.0) = 3.8;
uniform float vein_scale : hint_range(1.0, 24.0) = 3.8;
uniform float vein_width : hint_range(0.01, 0.35) = 0.052;
uniform float pulse_speed : hint_range(0.0, 12.0) = 3.2;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.30;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float dissolve_scale : hint_range(1.0, 20.0) = 8.5;
uniform float dissolve_edge_width : hint_range(0.02, 0.35) = 0.16;
uniform vec4 dissolve_char_color : source_color = vec4(0.18, 0.02, 0.015, 1.0);
uniform vec4 dissolve_ember_color : source_color = vec4(1.0, 0.72, 0.20, 1.0);

varying vec3 v_local_pos;

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	// Procedural edge-eroded noise dissolution for shard breakup (replaces uniform shrink-to-zero)
	float edge_burn = 0.0;
	if (dissolve > 0.001) {
		vec2 dis_uv = v_local_pos.xy * dissolve_scale + vec2(v_local_pos.z * dissolve_scale * 1.37, v_local_pos.x * 2.1);
		float n_dis = vfx_fbm(dis_uv) * 0.72 + vfx_ridged(dis_uv * 1.6) * 0.28;
		float cut = clamp(dissolve * 1.08, 0.0, 1.08);
		if (n_dis < cut) {
			discard;
		}
		edge_burn = 1.0 - smoothstep(cut, cut + dissolve_edge_width, n_dis);
	}

	// Sparse sharp cleavage fractures rather than busy fine cobwebs
	vec2 p_xy = v_local_pos.xy * vein_scale + vec2(v_local_pos.z * 1.4);
	float edge_a = vfx_voronoi_edge(p_xy);
	float crack = 1.0 - smoothstep(0.0, vein_width, edge_a);
	// Modulate crack continuity with low-freq noise so only ~50% of seams ignite
	float seam_mask = smoothstep(0.32, 0.68, vfx_fbm(p_xy * 0.9 + vec2(3.1, 1.7)));
	crack *= seam_mask;

	float micro = vfx_fbm(p_xy * 3.2);
	float fres = vfx_fresnel(NORMAL, VIEW, rim_power);
	float pulse = 1.0 + sin(TIME * pulse_speed + v_local_pos.y * 6.0) * pulse_amount;

	ALBEDO = mix(base_color.rgb, rim_color.rgb * 0.18, fres * 0.42);
	METALLIC = metallic_val;
	ROUGHNESS = clamp(roughness_val + (micro - 0.5) * 0.08, 0.05, 0.58);
	SPECULAR = 0.78;

	vec3 vein_emit = mix(vein_color.rgb, vec3(1.0, 0.98, 0.92), crack * 0.38) * crack * vein_energy * pulse;
	vec3 rim_emit = rim_color.rgb * fres * rim_energy;
	vec3 burn_emit = vec3(0.0);
	if (edge_burn > 0.001) {
		burn_emit = vfx_thermal_shift_ramp(
			edge_burn, dissolve_char_color.rgb, rim_color.rgb, dissolve_ember_color.rgb,
			vec3(1.0, 0.98, 0.92), max(vein_energy * 2.2, 6.5)
		) * edge_burn;
	}
	EMISSION = vein_emit + rim_emit + burn_emit;
}
