shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/vfx_enemy_common.gdshaderinc"

// Matte Obsidian x Faceted Crystal Enemy Death Shatter Shader.
// Replaces glazed candy CLEARCOAT=1.0 with micro-roughness noise-modulated clearcoat [0.25, 0.62],
// and upgrades Sloth (0) & Wrath (2) shards to crisp noise-etched dissolution with glowing
// thermal etch fronts (matching Fear (1) & Sorrow (3) dissolution quality).
// 0 = Sloth amber crystal fracture & noise-etched golden ember dissolve
// 1 = Fear obsidian mirror shards & void-violet edge dissolve
// 2 = Wrath charred magma-core fracture & noise-etched ember dissolve
// 3 = Sorrow deep-sea tear crystal fracture & upward mist vaporization
// 4 = Wrath Spire volcanic eruption crystal spikes (persistent, non-dissolving)
uniform int realm_mode = 2;
uniform float preset_surge : hint_range(0.0, 1.0) = 0.0;
uniform float fracture_age : hint_range(0.0, 1.0) = 0.15;
uniform float detail_scale : hint_range(0.1, 2.0) = 1.0;
uniform float time_offset = 0.0;
uniform vec4 base_color : source_color = vec4(0.06, 0.015, 0.014, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.20, 0.02, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.78, 0.32, 1.0);

varying vec3 v_local;
varying vec3 v_world;

void vertex() {
	v_local = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME + time_offset;
	float surge = preset_surge;
	float hdr = mix(1.0, 1.32, surge);

	vec3 n = vfx_flat_facet_normal(VERTEX, NORMAL);
	vec3 view_dir = normalize(VIEW);
	if (dot(n, view_dir) < 0.0) {
		n = -n;
	}
	NORMAL = n;

	float ndv = clamp(dot(n, view_dir), 0.0, 1.0);
	float fres = vfx_fresnel(ndv, mix(3.4, 2.7, surge));
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 v_w = normalize((INV_VIEW_MATRIX * vec4(view_dir, 0.0)).xyz);
	vec3 r_out = reflect(-v_w, n_w);
	vec3 r_in = refract(-v_w, n_w, 1.0 / 1.62);
	float surf_glint = vfx_studio_glint(r_out);
	float inner_glint = vfx_studio_glint(reflect(r_in, normalize(-r_in - n_w * 0.38)));

	vec2 vor = vfx_voronoi2((v_local.xy + v_local.zy * 0.65) * (2.2 * detail_scale) + vec2(time_offset, 0.0));
	float seam = 1.0 - smoothstep(0.012, 0.095, vor.y);
	float fresh_heat = exp(-fracture_age * mix(3.2, 2.1, surge));
	float dissolve_noise = vfx_fbm3(v_local * (3.2 * detail_scale) + vec3(time_offset, -t * 0.7, 0.0));
	float micro_grain = vfx_fbm3(v_local * 8.5 + vec3(time_offset * 1.3));

	float alpha = COLOR.a;

	if (realm_mode == 0) {
		// SLOTH: Dark matte burnt-amber crystal cleavage + noise-etched golden dissolution
		float bubble = 1.0 - smoothstep(0.05, 0.20, vor.x);
		vec3 deep_amber = mix(vec3(0.045, 0.018, 0.004), base_color.rgb * 0.45, 0.5);
		ALBEDO = mix(deep_amber, core_color.rgb * 0.32, inner_glint * 0.42);
		METALLIC = 0.20;
		ROUGHNESS = mix(0.28, 0.54, micro_grain);
		SPECULAR = 0.68;
		CLEARCOAT = mix(0.25, 0.60, clamp((1.0 - micro_grain) * 0.6 + fres * 0.45, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = mix(0.16, 0.36, micro_grain);

		float dissolve_t = smoothstep(0.24, 0.96, fracture_age);
		float etch_edge = smoothstep(dissolve_t - 0.12, dissolve_t + 0.05, dissolve_noise);
		float etch_glow = (1.0 - smoothstep(0.0, 0.14, abs(dissolve_noise - dissolve_t))) * step(0.02, dissolve_t);
		if (dissolve_noise < dissolve_t - 0.06) { discard; }

		float heat = clamp(seam * fresh_heat * 0.85 + etch_glow * 0.95 + fres * 0.65, 0.0, 1.0);
		vec3 em = vfx_realm_thermal_ramp(heat, 0, mix(2.6, 3.4, surge)) * (0.35 + 0.65 * max(seam * fresh_heat, max(etch_glow, fres)))
			+ core_color.rgb * (inner_glint * 0.55 + bubble * 0.42)
			+ rim_color.rgb * (surf_glint * 0.45 + etch_glow * 1.45);
		EMISSION = em * hdr;
		alpha *= clamp(0.92 * etch_edge, 0.0, 1.0);

	} else if (realm_mode == 1) {
		// FEAR: Matte-obsidian mirror shards + jagged dark-violet rift edge dissolve
		ALBEDO = vec3(0.010, 0.006, 0.018);
		METALLIC = 0.68;
		ROUGHNESS = mix(0.24, 0.48, micro_grain);
		SPECULAR = 0.78;
		CLEARCOAT = mix(0.25, 0.62, clamp((1.0 - micro_grain) * 0.6 + fres * 0.45, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = mix(0.14, 0.32, micro_grain);

		float dissolve_t = smoothstep(0.30, 0.95, fracture_age);
		float rift_edge = smoothstep(dissolve_t - 0.14, dissolve_t + 0.04, dissolve_noise);
		float rift_glow = (1.0 - smoothstep(0.0, 0.12, abs(dissolve_noise - dissolve_t))) * step(0.02, dissolve_t);
		if (dissolve_noise < dissolve_t - 0.05) { discard; }

		vec3 em = core_color.rgb * (inner_glint * 0.50 + seam * fresh_heat * 1.55 + rift_glow * 3.0)
			+ rim_color.rgb * (surf_glint * 0.55 + fres * (1.75 + fresh_heat * 1.05));
		EMISSION = em * hdr;
		alpha *= clamp(rift_edge, 0.0, 1.0);

	} else if (realm_mode == 2 || realm_mode == 4) {
		// WRATH SHATTER / SPIRE ERUPTION: pitch-black matte volcanic basalt + molten fault-lines + ember etch dissolve
		float is_spire = realm_mode == 4 ? 1.0 : 0.0;
		float thermal = clamp(fresh_heat + (is_spire > 0.5 ? 0.35 : 0.12), 0.0, 1.2);
		float crack_w = mix(0.075, 0.115, surge) * (is_spire > 0.5 ? 0.88 : 1.0);
		float lava_crack = (1.0 - smoothstep(0.012, crack_w, vor.y)) * thermal;
		float crack_weight = smoothstep(0.35, 0.85, detail_scale);
		lava_crack *= crack_weight;
		float base_glow = is_spire > 0.5 ? pow(smoothstep(1.55, 0.0, v_local.y), 1.8) * 1.35 : 0.0;
		float tip_dark = is_spire > 0.5 ? smoothstep(2.6, 0.6, v_local.y) : 1.0;

		float etch_edge = 1.0;
		float etch_glow = 0.0;
		if (is_spire < 0.5) {
			float dissolve_t = smoothstep(0.28, 0.96, fracture_age);
			etch_edge = smoothstep(dissolve_t - 0.12, dissolve_t + 0.05, dissolve_noise);
			etch_glow = (1.0 - smoothstep(0.0, 0.14, abs(dissolve_noise - dissolve_t))) * step(0.02, dissolve_t);
			if (dissolve_noise < dissolve_t - 0.06) { discard; }
		}

		ALBEDO = vec3(0.016, 0.009, 0.008);
		METALLIC = 0.24;
		ROUGHNESS = mix(0.76, 0.22, clamp(lava_crack + base_glow, 0.0, 1.0));
		SPECULAR = 0.56;
		CLEARCOAT = mix(0.25, 0.52, clamp(lava_crack * 0.7 + micro_grain * 0.3, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = 0.30;

		float heat = clamp(lava_crack * 0.85 * tip_dark + base_glow * 0.75 + etch_glow * 0.95 + fres * 0.55, 0.0, 1.0);
		vec3 em = vfx_realm_thermal_ramp(heat, 1, mix(2.9, 3.7, surge)) * (0.32 + 0.68 * max(lava_crack, max(base_glow, max(etch_glow, fres))))
			+ core_color.rgb * (inner_glint * (1.0 - crack_weight) * 0.85)
			+ rim_color.rgb * (surf_glint * 0.32 + etch_glow * 1.35);
		EMISSION = em * hdr;
		alpha *= clamp(etch_edge, 0.0, 1.0);

	} else {
		// SORROW: Deep abyssal obsidian-sapphire tear crystal + upward mist vaporization
		vec2 caust = vfx_voronoi2((v_local.xy + r_in.xy * 0.3) * (3.2 * detail_scale) + vec2(t * 0.6, -t * 1.0));
		float caustic_line = (1.0 - smoothstep(0.0, 0.16, caust.y)) * smoothstep(0.35, 0.85, detail_scale);

		ALBEDO = mix(vec3(0.006, 0.016, 0.042), vec3(0.018, 0.11, 0.28), inner_glint * 0.45);
		METALLIC = 0.16;
		ROUGHNESS = mix(0.22, 0.46, micro_grain);
		SPECULAR = 0.72;
		CLEARCOAT = mix(0.25, 0.62, clamp((1.0 - micro_grain) * 0.6 + fres * 0.45, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = mix(0.14, 0.34, micro_grain);

		float vap_front = smoothstep(0.18, 0.96, fracture_age);
		float vap_mask = dissolve_noise + clamp(v_local.y * 0.25, -0.2, 0.2);
		float mist_band = (1.0 - smoothstep(0.0, 0.16, abs(vap_mask - vap_front))) * step(0.02, vap_front);
		if (vap_mask < vap_front - 0.08) { discard; }

		vec3 em = vec3(0.04, 0.42, 0.96) * (inner_glint * 0.65 + caustic_line * 1.15 + fresh_heat * 0.95)
			+ vec3(0.55, 0.90, 1.0) * (fres * (1.75 + fresh_heat * 0.85) + surf_glint * 0.45 + mist_band * 2.4);
		EMISSION = em * hdr;

		float mist_alpha = smoothstep(vap_front - 0.08, vap_front + 0.14, vap_mask);
		alpha *= clamp((0.76 + fres * 0.22 + mist_band * 0.20) * mist_alpha, 0.0, 0.96);
	}

	if (alpha < 0.02) { discard; }
	ALPHA = alpha;
}
