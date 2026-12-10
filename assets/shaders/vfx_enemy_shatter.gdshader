shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/vfx_enemy_common.gdshaderinc"

// 0 = Sloth amber crystal fracture & dust fade
// 1 = Fear obsidian mirror shards & void-violet edge dissolve
// 2 = Wrath charred magma-core fracture cooling to embers
// 3 = Sorrow deep-sea tear crystal fracture & upward mist vaporization
// 4 = Wrath Spire volcanic eruption crystal spikes
uniform int realm_mode = 2;
uniform float preset_surge : hint_range(0.0, 1.0) = 0.0;
uniform float fracture_age : hint_range(0.0, 1.0) = 0.15;
// Set < 0.5 for tiny CrystalBurst GPU shards so they read as clean faceted gems, not noisy dots.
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
	float fres = vfx_fresnel(ndv, mix(3.0, 2.4, surge));
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 v_w = normalize((INV_VIEW_MATRIX * vec4(view_dir, 0.0)).xyz);
	vec3 r_out = reflect(-v_w, n_w);
	vec3 r_in = refract(-v_w, n_w, 1.0 / 1.62);
	float surf_glint = vfx_studio_glint(r_out);
	float inner_glint = vfx_studio_glint(reflect(r_in, normalize(-r_in - n_w * 0.38)));

	// Macro-scale Voronoi for bold volcanic/crystal fault-lines (never speckled honeycomb!)
	vec2 vor = vfx_voronoi2((v_local.xy + v_local.zy * 0.65) * (2.2 * detail_scale) + vec2(time_offset, 0.0));
	float seam = 1.0 - smoothstep(0.012, 0.095, vor.y);
	float fresh_heat = exp(-fracture_age * mix(3.2, 2.1, surge));
	float dissolve_noise = vfx_fbm3(v_local * (2.8 * detail_scale) + vec3(0.0, -t * 0.7, 0.0));

	float alpha = COLOR.a;

	if (realm_mode == 0) {
		// SLOTH: Rich dark burnt-amber crystal cleavage with glowing golden veins
		float bubble = 1.0 - smoothstep(0.05, 0.20, vor.x);
		vec3 deep_amber = mix(vec3(0.06, 0.022, 0.004), base_color.rgb * 0.55, 0.5);
		ALBEDO = mix(deep_amber, core_color.rgb * 0.42, inner_glint * 0.48);
		METALLIC = 0.22;
		ROUGHNESS = 0.12;
		SPECULAR = 0.94;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.03;

		vec3 em = core_color.rgb * (inner_glint * 0.72 + bubble * 0.42 + seam * fresh_heat * 1.45)
			+ rim_color.rgb * (fres * (1.25 + fresh_heat * 0.95) + surf_glint * 0.55);
		EMISSION = em * hdr;

		float fade = 1.0 - smoothstep(0.62, 0.98, fracture_age + (dissolve_noise - 0.5) * 0.25);
		alpha *= clamp(0.90 * fade, 0.0, 1.0);

	} else if (realm_mode == 1) {
		// FEAR: Razor pitch-black obsidian mirror shards + jagged dark-violet rift edge dissolve
		ALBEDO = vec3(0.010, 0.005, 0.020);
		METALLIC = 0.90;
		ROUGHNESS = 0.045;
		SPECULAR = 1.0;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.015;

		float dissolve_t = smoothstep(0.32, 0.95, fracture_age);
		float rift_edge = smoothstep(dissolve_t - 0.14, dissolve_t + 0.04, dissolve_noise);
		float rift_glow = (1.0 - smoothstep(0.0, 0.12, abs(dissolve_noise - dissolve_t))) * step(0.02, dissolve_t);
		if (dissolve_noise < dissolve_t - 0.05) { discard; }

		vec3 em = core_color.rgb * (inner_glint * 0.65 + seam * fresh_heat * 1.6 + rift_glow * 3.2)
			+ rim_color.rgb * (surf_glint * 0.75 + fres * (1.75 + fresh_heat * 1.1));
		EMISSION = em * hdr;
		alpha *= clamp(rift_edge, 0.0, 1.0);

	} else if (realm_mode == 2 || realm_mode == 4) {
		// WRATH SHATTER / SPIRE ERUPTION: 80% pitch-black volcanic basalt + bold molten fault-lines
		float is_spire = realm_mode == 4 ? 1.0 : 0.0;
		float thermal = clamp(fresh_heat + (is_spire > 0.5 ? 0.35 : 0.12), 0.0, 1.2);
		float crack_w = mix(0.075, 0.115, surge) * (is_spire > 0.5 ? 0.88 : 1.0);
		float lava_crack = (1.0 - smoothstep(0.012, crack_w, vor.y)) * thermal;
		// For small GPU burst shards (detail_scale < 0.5), rely on clean facet optics instead of Voronoi dots
		float crack_weight = smoothstep(0.35, 0.85, detail_scale);
		lava_crack *= crack_weight;
		float base_glow = is_spire > 0.5 ? pow(smoothstep(1.55, 0.0, v_local.y), 1.8) * 1.35 : 0.0;
		float tip_dark = is_spire > 0.5 ? smoothstep(2.6, 0.6, v_local.y) : 1.0;

		ALBEDO = vec3(0.018, 0.009, 0.008);
		METALLIC = 0.28;
		ROUGHNESS = mix(0.72, 0.18, clamp(lava_crack + base_glow, 0.0, 1.0));
		SPECULAR = 0.62;
		CLEARCOAT = 0.35;

		vec3 deep_magma = vec3(0.98, 0.12, 0.01);
		vec3 white_hot = vec3(1.0, 0.74, 0.24);
		vec3 em = deep_magma * (
				lava_crack * 2.4 * tip_dark
				+ base_glow * 2.2
				+ inner_glint * (1.0 - crack_weight) * 1.3
				+ fres * (1.35 + thermal * 0.95)
			)
			+ white_hot * (pow(lava_crack, 2.2) * 2.6 * tip_dark + pow(base_glow, 2.0) * 1.6 + surf_glint * 0.38);
		EMISSION = em * hdr;

		float fade = is_spire > 0.5 ? 1.0 : (1.0 - smoothstep(0.68, 1.0, fracture_age + (dissolve_noise - 0.5) * 0.2));
		alpha *= clamp(fade, 0.0, 1.0);

	} else {
		// SORROW: Deep abyssal obsidian-sapphire tear crystal + upward mist vaporization
		vec2 caust = vfx_voronoi2((v_local.xy + r_in.xy * 0.3) * (3.2 * detail_scale) + vec2(t * 0.6, -t * 1.0));
		float caustic_line = (1.0 - smoothstep(0.0, 0.16, caust.y)) * smoothstep(0.35, 0.85, detail_scale);

		ALBEDO = mix(vec3(0.004, 0.018, 0.048), vec3(0.02, 0.14, 0.34), inner_glint * 0.52);
		METALLIC = 0.16;
		ROUGHNESS = 0.035;
		SPECULAR = 0.98;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.012;

		float vap_front = smoothstep(0.18, 0.96, fracture_age);
		float vap_mask = dissolve_noise + clamp(v_local.y * 0.25, -0.2, 0.2);
		float mist_band = (1.0 - smoothstep(0.0, 0.16, abs(vap_mask - vap_front))) * step(0.02, vap_front);
		if (vap_mask < vap_front - 0.08) { discard; }

		vec3 em = vec3(0.04, 0.42, 0.96) * (inner_glint * 1.05 + caustic_line * 1.15 + fresh_heat * 0.95)
			+ vec3(0.55, 0.90, 1.0) * (fres * (1.75 + fresh_heat * 0.85) + surf_glint * 0.78 + mist_band * 2.4);
		EMISSION = em * hdr;

		float mist_alpha = smoothstep(vap_front - 0.08, vap_front + 0.14, vap_mask);
		alpha *= clamp((0.76 + fres * 0.22 + mist_band * 0.20) * mist_alpha, 0.0, 0.96);
	}

	if (alpha < 0.02) { discard; }
	ALPHA = alpha;
}
