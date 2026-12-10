shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/vfx_enemy_common.gdshaderinc"

// 0 = Sorrow liquid obsidian water-drop (pitch-dark glass + deep sapphire refracted core)
// 1 = Sloth viscous amber resin core (rich burnt-honey glass + glowing bubbles)
// 2 = Wrath charred volcanic lava bolt (black basalt facets + molten veins)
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

	if (realm_mode == 0) {
		// SORROW: Deep liquid obsidian glass water-drop with intense internal sapphire caustic core
		vec3 flow_p = v_local * 7.0 + vec3(0.0, -t * 1.4, t * 5.0);
		float n_a = vfx_fbm3(flow_p);
		float n_b = vfx_fbm3(flow_p + vec3(0.18, 0.0, 0.0));
		float n_c = vfx_fbm3(flow_p + vec3(0.0, 0.18, 0.0));
		vec3 bump = normalize(vec3((n_a - n_b) * 2.6, (n_a - n_c) * 2.6, 1.0));
		n_view = normalize(TANGENT * bump.x + BINORMAL * bump.y + n_view * bump.z);
		NORMAL = n_view;

		float ndv = clamp(dot(n_view, view_dir), 0.0, 1.0);
		float fres = vfx_fresnel(ndv, mix(3.1, 2.5, surge));
		vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(n_view, 0.0)).xyz);
		vec3 v_w = normalize((INV_VIEW_MATRIX * vec4(view_dir, 0.0)).xyz);
		vec3 r_out = reflect(-v_w, n_w);
		vec3 r_in = refract(-v_w, n_w, 1.0 / 1.333);

		vec2 caust_uv = (v_local.xy + r_in.xy * 0.35) * 5.2 + vec2(t * 0.9, -t * 1.3);
		vec2 vor = vfx_voronoi2(caust_uv);
		float caustic = (1.0 - smoothstep(0.0, 0.18, vor.y)) * smoothstep(0.15, 0.85, ndv);
		// Tight focal jewel core in center so mid-body stays dark glossy obsidian
		float jewel_core = pow(ndv, 4.2) * (0.65 + 0.55 * n_a);
		float glint = vfx_studio_glint(r_out);

		ALBEDO = vec3(0.004, 0.012, 0.032);
		METALLIC = 0.24;
		ROUGHNESS = 0.035;
		SPECULAR = 0.96;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.015;

		vec3 deep_sapphire = vec3(0.03, 0.34, 0.95);
		vec3 electric_rim = vec3(0.42, 0.88, 1.0);
		vec3 em = deep_sapphire * (jewel_core * 1.9 + caustic * 1.35)
			+ electric_rim * (fres * mix(2.2, 3.0, surge) + glint * 0.52);
		EMISSION = em * hdr_boost;

	} else if (realm_mode == 1) {
		// SLOTH: Rich dark burnt-honey translucent amber resin + glowing bubbles
		vec3 n_w0 = normalize((INV_VIEW_MATRIX * vec4(n_view, 0.0)).xyz);
		vec3 v_w0 = normalize((INV_VIEW_MATRIX * vec4(view_dir, 0.0)).xyz);
		vec3 r_in = refract(-v_w0, n_w0, 1.0 / 1.54);

		vec2 uv_p = (v_local.xy + v_local.zy * 0.5 + r_in.xy * 0.28) * 4.8 + vec2(0.0, -t * 0.75);
		vec2 bub1 = vfx_voronoi2(uv_p);
		vec2 bub2 = vfx_voronoi2(uv_p * 1.8 + vec2(2.4, -t * 0.45));
		float bubble_spec = (1.0 - smoothstep(0.06, 0.19, bub1.x)) * 0.95
			+ (1.0 - smoothstep(0.04, 0.14, bub2.x)) * 0.65;
		float sediment = vfx_fbm3(v_local * 5.0 + vec3(0.0, -t * 0.6, t * 0.9));

		float s_dx = vfx_fbm3(v_local * 5.8 + vec3(0.12, -t * 0.5, 0.0)) - sediment;
		float s_dy = vfx_fbm3(v_local * 5.8 + vec3(0.0, 0.12 - t * 0.5, 0.0)) - sediment;
		vec3 bump = normalize(vec3(s_dx * 2.0, s_dy * 2.0, 1.0));
		n_view = normalize(TANGENT * bump.x + BINORMAL * bump.y + n_view * bump.z);
		NORMAL = n_view;

		float ndv = clamp(dot(n_view, view_dir), 0.0, 1.0);
		float fres = vfx_fresnel(ndv, mix(2.9, 2.3, surge));
		vec3 r_out = reflect(-v_w0, normalize((INV_VIEW_MATRIX * vec4(n_view, 0.0)).xyz));
		float glint = vfx_studio_glint(r_out);

		// Deep caramelized amber body so highlights & bubbles read like real glossy resin
		ALBEDO = mix(vec3(0.045, 0.014, 0.002), vec3(0.24, 0.085, 0.008), sediment * 0.65);
		METALLIC = 0.10;
		ROUGHNESS = mix(0.08, 0.18, sediment);
		SPECULAR = 0.92;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.03;

		vec3 amber_core = vec3(0.95, 0.38, 0.02);
		vec3 gold_rim = vec3(1.0, 0.78, 0.24);
		float core_depth = pow(ndv, 3.2) * (0.45 + 0.55 * sediment);
		float pulse = 0.90 + 0.10 * sin(t * 7.5 + charge_phase * 4.0);
		vec3 em = amber_core * (core_depth * 1.35 + bubble_spec * 1.15)
			+ gold_rim * (fres * mix(1.9, 2.7, surge) + pow(bubble_spec, 1.8) * 0.75 + glint * 0.42);
		EMISSION = em * pulse * (0.76 + 0.28 * charge_phase) * hdr_boost;

	} else if (realm_mode == 2) {
		// WRATH: Pitch-black basalt lance + glowing crimson-gold magma fissures
		n_view = vfx_flat_facet_normal(VERTEX, NORMAL);
		NORMAL = n_view;
		float ndv = clamp(dot(n_view, view_dir), 0.0, 1.0);
		float fres = vfx_fresnel(ndv, 2.6);

		vec2 crack_uv = (v_local.xy * 3.8 + vec2(v_local.z * 2.8, -t * 2.2));
		vec2 vor = vfx_voronoi2(crack_uv);
		float heat_noise = vfx_fbm2(crack_uv * 1.5 + vec2(0.0, -t * 1.8));
		float fissure = 1.0 - smoothstep(0.02, mix(0.12, 0.18, surge), vor.y);
		float white_core = 1.0 - smoothstep(0.0, 0.055, vor.y);
		float nose_heat = smoothstep(0.10, -0.36, v_local.z);

		ALBEDO = vec3(0.015, 0.008, 0.007);
		METALLIC = 0.26;
		ROUGHNESS = mix(0.74, 0.16, fissure);
		SPECULAR = 0.52;

		vec3 magma_red = vec3(1.0, 0.12, 0.01);
		vec3 magma_gold = vec3(1.0, 0.74, 0.24);
		float magma_power = clamp(fissure * (0.75 + 0.5 * heat_noise) + nose_heat * 0.5, 0.0, 1.4);
		vec3 em = magma_red * (magma_power * 2.1 + fres * mix(2.2, 3.0, surge))
			+ magma_gold * (white_core * 2.5 + pow(ndv, 3.0) * nose_heat * 1.6);
		EMISSION = em * hdr_boost;

	} else {
		// FLAWLESS / PRIDE: Razor-black mirror obsidian + brushed antique-gold refractive edges
		n_view = vfx_flat_facet_normal(VERTEX, NORMAL);
		NORMAL = n_view;
		float ndv = clamp(dot(n_view, view_dir), 0.0, 1.0);
		float fres = vfx_fresnel(ndv, mix(3.4, 2.6, surge));
		vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(n_view, 0.0)).xyz);
		vec3 v_w = normalize((INV_VIEW_MATRIX * vec4(view_dir, 0.0)).xyz);
		vec3 r_out = reflect(-v_w, n_w);
		vec3 r_in = refract(-v_w, n_w, 1.0 / 1.65);

		float glint = vfx_studio_glint(r_out);
		float inner_glint = vfx_studio_glint(reflect(r_in, normalize(-r_in - n_w * 0.35)));
		float filigree = 1.0 - smoothstep(0.0, 0.055, abs(sin((v_local.y + v_local.z) * 14.0 - t * 4.0)));

		ALBEDO = vec3(0.006, 0.007, 0.012);
		METALLIC = 0.90;
		ROUGHNESS = 0.038;
		SPECULAR = 1.0;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.012;

		vec3 antique_gold = vec3(0.95, 0.68, 0.22);
		vec3 platinum = vec3(1.0, 0.94, 0.78);
		vec3 em = antique_gold * (inner_glint * 0.52 + filigree * mix(0.85, 1.35, surge) + fres * mix(2.4, 3.2, surge))
			+ platinum * (glint * 0.55 + pow(fres, 2.6) * 1.45);
		EMISSION = em * hdr_boost;
	}
}
