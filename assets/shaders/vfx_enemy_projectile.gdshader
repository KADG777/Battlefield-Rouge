shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/vfx_enemy_common.gdshaderinc"

// Matte Obsidian x Hard-Faceted Crystal Enemy Projectile Shader.
// Eliminates "glazed candy" look: CLEARCOAT is noise-modulated strictly in [0.25, 0.65]
// across matte obsidian facets colliding with razor-narrow cold/hot crystal edges.
// 0 = Sorrow liquid obsidian water-drop (matte wet obsidian + deep sapphire caustic core)
// 1 = Sloth viscous amber resin core (dark obsidian-amber cleavage + glowing bubbles)
// 2 = Wrath charred volcanic lava bolt (matte black basalt facets + molten veins)
// 3 = Flawless mirror obsidian-gold prism / verdict blade
uniform int realm_mode = 0;
uniform float preset_surge : hint_range(0.0, 1.0) = 0.0;
uniform float charge_phase : hint_range(0.0, 1.0) = 1.0;
uniform float time_offset = 0.0;
uniform vec4 core_tint : source_color = vec4(0.08, 0.56, 1.0, 1.0);
uniform vec4 rim_tint : source_color = vec4(0.58, 0.92, 1.0, 1.0);

varying vec3 v_local;
varying vec3 v_world_n;

void vertex() {
	float t = TIME + time_offset;
	vec3 p = VERTEX;
	if (realm_mode == 0) {
		float ripple = sin(p.z * 16.0 - t * 11.0 + p.y * 8.0) * 0.015
			+ cos(p.x * 14.0 + t * 8.5) * 0.010;
		p += NORMAL * ripple * (0.75 + 0.45 * preset_surge);
	} else if (realm_mode == 1) {
		float swell = sin(p.y * 9.0 - t * 3.4 + p.x * 6.0) * 0.020
			+ cos(p.z * 10.0 + t * 2.6) * 0.014;
		p += NORMAL * swell * (0.8 + 0.35 * preset_surge);
	} else if (realm_mode == 2) {
		float quake = (vfx_vnoise3(p * 6.5 + vec3(0.0, 0.0, t * 7.0)) - 0.5) * 0.024;
		p += NORMAL * quake * (0.85 + 0.5 * preset_surge);
	}
	VERTEX = p;
	v_local = p;
	v_world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float t = TIME + time_offset;
	float surge = preset_surge;
	float hdr_boost = mix(1.0, 1.32, surge);

	vec3 n_view = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	// Micro-roughness mineral noise breaks uniform glossy candy coat into [0.25, 0.65] facets.
	float micro_grain = vfx_fbm3(v_local * 9.5 + vec3(time_offset * 1.7));

	if (realm_mode == 0) {
		// SORROW: Matte-obsidian chilled tear crystal + razor cold sapphire facet edges
		vec3 flow_p = v_local * 7.0 + vec3(0.0, -t * 1.4, t * 5.0);
		float n_a = vfx_fbm3(flow_p);
		float n_b = vfx_fbm3(flow_p + vec3(0.18, 0.0, 0.0));
		float n_c = vfx_fbm3(flow_p + vec3(0.0, 0.18, 0.0));
		vec3 bump = normalize(vec3((n_a - n_b) * 2.6, (n_a - n_c) * 2.6, 1.0));
		n_view = normalize(TANGENT * bump.x + BINORMAL * bump.y + n_view * bump.z);
		NORMAL = n_view;

		float ndv = clamp(dot(n_view, view_dir), 0.0, 1.0);
		float fres = vfx_fresnel(ndv, mix(3.8, 3.0, surge));
		vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(n_view, 0.0)).xyz);
		vec3 v_w = normalize((INV_VIEW_MATRIX * vec4(view_dir, 0.0)).xyz);
		vec3 r_out = reflect(-v_w, n_w);
		vec3 r_in = refract(-v_w, n_w, 1.0 / 1.333);

		vec2 caust_uv = (v_local.xy + r_in.xy * 0.35) * 5.2 + vec2(t * 0.9, -t * 1.3);
		vec2 vor = vfx_voronoi2(caust_uv);
		float caustic = (1.0 - smoothstep(0.0, 0.16, vor.y)) * smoothstep(0.18, 0.85, ndv);
		float jewel_core = pow(ndv, 4.4) * (0.60 + 0.50 * n_a);
		float glint = vfx_studio_glint(r_out);

		ALBEDO = vec3(0.008, 0.016, 0.032);
		METALLIC = 0.18;
		ROUGHNESS = mix(0.22, 0.48, micro_grain);
		SPECULAR = 0.68;
		CLEARCOAT = mix(0.25, 0.65, clamp((1.0 - micro_grain) * 0.65 + fres * 0.55, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = mix(0.14, 0.34, micro_grain);

		float heat = clamp(jewel_core * 0.65 + caustic * 0.72 + fres * 0.95, 0.0, 1.0);
		vec3 em = vfx_realm_thermal_ramp(heat, 3, mix(2.4, 3.2, surge)) * (0.32 + 0.68 * max(caustic, fres))
			+ rim_tint.rgb * (pow(fres, 1.8) * 1.35 + glint * 0.35);
		EMISSION = em * hdr_boost;

	} else if (realm_mode == 1) {
		// SLOTH: Dark matte-carved amber-obsidian resin + internal suspended golden bubbles
		vec3 n_w0 = normalize((INV_VIEW_MATRIX * vec4(n_view, 0.0)).xyz);
		vec3 v_w0 = normalize((INV_VIEW_MATRIX * vec4(view_dir, 0.0)).xyz);
		vec3 r_in = refract(-v_w0, n_w0, 1.0 / 1.54);

		vec2 uv_p = (v_local.xy + v_local.zy * 0.5 + r_in.xy * 0.28) * 4.8 + vec2(0.0, -t * 0.75);
		vec2 bub1 = vfx_voronoi2(uv_p);
		vec2 bub2 = vfx_voronoi2(uv_p * 1.8 + vec2(2.4, -t * 0.45));
		float bubble_spec = (1.0 - smoothstep(0.05, 0.17, bub1.x)) * 0.95
			+ (1.0 - smoothstep(0.04, 0.13, bub2.x)) * 0.65;
		float sediment = vfx_fbm3(v_local * 5.0 + vec3(0.0, -t * 0.6, t * 0.9));

		float s_dx = vfx_fbm3(v_local * 5.8 + vec3(0.12, -t * 0.5, 0.0)) - sediment;
		float s_dy = vfx_fbm3(v_local * 5.8 + vec3(0.0, 0.12 - t * 0.5, 0.0)) - sediment;
		vec3 bump = normalize(vec3(s_dx * 2.0, s_dy * 2.0, 1.0));
		n_view = normalize(TANGENT * bump.x + BINORMAL * bump.y + n_view * bump.z);
		NORMAL = n_view;

		float ndv = clamp(dot(n_view, view_dir), 0.0, 1.0);
		float fres = vfx_fresnel(ndv, mix(3.6, 2.8, surge));
		vec3 r_out = reflect(-v_w0, normalize((INV_VIEW_MATRIX * vec4(n_view, 0.0)).xyz));
		float glint = vfx_studio_glint(r_out);

		ALBEDO = mix(vec3(0.032, 0.012, 0.003), vec3(0.16, 0.06, 0.008), sediment * 0.55);
		METALLIC = 0.12;
		ROUGHNESS = mix(0.28, 0.56, clamp(sediment * 0.65 + micro_grain * 0.35, 0.0, 1.0));
		SPECULAR = 0.64;
		CLEARCOAT = mix(0.25, 0.62, clamp((1.0 - sediment) * 0.6 + fres * 0.5, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = mix(0.16, 0.38, micro_grain);

		float core_depth = pow(ndv, 3.4) * (0.45 + 0.55 * sediment);
		float pulse = 0.90 + 0.10 * sin(t * 7.5 + charge_phase * 4.0);
		float heat = clamp(core_depth * 0.62 + bubble_spec * 0.78 + fres * 0.88, 0.0, 1.0);
		vec3 em = vfx_realm_thermal_ramp(heat, 0, mix(2.3, 3.0, surge)) * (0.36 + 0.64 * max(bubble_spec, fres))
			+ vec3(1.0, 0.90, 0.58) * (pow(fres, 2.0) * 1.15 + glint * 0.30);
		EMISSION = em * pulse * (0.76 + 0.28 * charge_phase) * hdr_boost;

	} else if (realm_mode == 2) {
		// WRATH: Matte pitch-black basalt lance + glowing crimson-gold magma fissures
		n_view = vfx_flat_facet_normal(VERTEX, NORMAL);
		NORMAL = n_view;
		float ndv = clamp(dot(n_view, view_dir), 0.0, 1.0);
		float fres = vfx_fresnel(ndv, 3.2);

		vec2 crack_uv = (v_local.xy * 3.8 + vec2(v_local.z * 2.8, -t * 2.2));
		vec2 vor = vfx_voronoi2(crack_uv);
		float heat_noise = vfx_fbm2(crack_uv * 1.5 + vec2(0.0, -t * 1.8));
		float fissure = 1.0 - smoothstep(0.02, mix(0.12, 0.17, surge), vor.y);
		float white_core = 1.0 - smoothstep(0.0, 0.052, vor.y);
		float nose_heat = smoothstep(0.10, -0.36, v_local.z);

		ALBEDO = vec3(0.014, 0.008, 0.007);
		METALLIC = 0.22;
		ROUGHNESS = mix(0.76, 0.24, fissure);
		SPECULAR = 0.48;
		CLEARCOAT = mix(0.25, 0.55, clamp(fissure * 0.7 + micro_grain * 0.3, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = mix(0.28, 0.48, 1.0 - fissure);

		float magma_heat = clamp(fissure * (0.72 + 0.45 * heat_noise) + nose_heat * 0.48 + white_core * 0.55 + fres * 0.65, 0.0, 1.0);
		vec3 em = vfx_realm_thermal_ramp(magma_heat, 1, mix(2.8, 3.6, surge)) * (0.28 + 0.72 * max(fissure, max(fres, nose_heat)));
		EMISSION = em * hdr_boost;

	} else {
		// FLAWLESS / PRIDE: Matte-carved obsidian facets colliding with razor antique-gold / cold-crystal edges
		n_view = vfx_flat_facet_normal(VERTEX, NORMAL);
		NORMAL = n_view;
		float ndv = clamp(dot(n_view, view_dir), 0.0, 1.0);
		float fres = vfx_fresnel(ndv, mix(4.0, 3.1, surge));
		vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(n_view, 0.0)).xyz);
		vec3 v_w = normalize((INV_VIEW_MATRIX * vec4(view_dir, 0.0)).xyz);
		vec3 r_out = reflect(-v_w, n_w);
		vec3 r_in = refract(-v_w, n_w, 1.0 / 1.65);

		float glint = vfx_studio_glint(r_out);
		float inner_glint = vfx_studio_glint(reflect(r_in, normalize(-r_in - n_w * 0.35)));
		float filigree = 1.0 - smoothstep(0.0, 0.048, abs(sin((v_local.y + v_local.z) * 14.0 - t * 4.0)));

		ALBEDO = vec3(0.010, 0.010, 0.016);
		METALLIC = 0.68;
		ROUGHNESS = mix(0.26, 0.52, micro_grain);
		SPECULAR = 0.76;
		CLEARCOAT = mix(0.25, 0.65, clamp((1.0 - micro_grain) * 0.58 + fres * 0.55, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = mix(0.14, 0.32, micro_grain);

		vec3 antique_gold = mix(core_tint.rgb, vec3(0.95, 0.68, 0.22), 0.45);
		vec3 platinum = mix(rim_tint.rgb, vec3(1.0, 0.96, 0.86), 0.55);
		vec3 em = antique_gold * (inner_glint * 0.35 + filigree * mix(0.90, 1.40, surge) + fres * mix(2.2, 3.0, surge))
			+ platinum * (glint * 0.35 + pow(fres, 2.4) * 1.85);
		EMISSION = em * hdr_boost;
	}
}
