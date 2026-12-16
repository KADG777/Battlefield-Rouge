shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "res://assets/shaders/vfx_weapon_common.gdshaderinc"

// Ground molten basalt-lava scorch patch (mode = 0) & casing mine radar pulse ring (mode = 1).
uniform vec4 char_color : source_color = vec4(0.042, 0.018, 0.014, 1.0);
uniform vec4 outer_ember : source_color = vec4(0.92, 0.14, 0.03, 1.0);
uniform vec4 mid_ember : source_color = vec4(1.0, 0.48, 0.08, 1.0);
uniform vec4 core_ember : source_color = vec4(1.0, 0.94, 0.74, 1.0);
uniform vec4 prism_accent : source_color = vec4(0.32, 0.86, 1.0, 1.0);
uniform float mode : hint_range(0.0, 1.0) = 0.0;
uniform float life_ratio : hint_range(0.0, 1.0) = 1.0; // 1 = fresh molten, 0 = cooled/expired
uniform float hdr_peak : hint_range(1.0, 16.0) = 6.5;
uniform float pulse_phase : hint_range(0.0, 100.0) = 0.0;
uniform float armed_amount : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_patch_size;

float _triplanar_fbm(vec3 wpos, vec3 wnorm, float scale) {
	vec3 w = pow(max(abs(wnorm), vec3(0.0001)), vec3(6.0));
	w /= (w.x + w.y + w.z);
	float v = 0.0;
	if (w.y > 0.01) {
		v += w.y * vfx_fbm(wpos.xz * scale);
	}
	if (w.x > 0.01) {
		v += w.x * vfx_fbm(wpos.zy * scale);
	}
	if (w.z > 0.01) {
		v += w.z * vfx_fbm(wpos.xy * scale);
	}
	return v;
}

float _triplanar_voronoi(vec3 wpos, vec3 wnorm, float scale, vec2 warp) {
	vec3 w = pow(max(abs(wnorm), vec3(0.0001)), vec3(6.0));
	w /= (w.x + w.y + w.z);
	float v = 0.0;
	if (w.y > 0.01) {
		v += w.y * vfx_voronoi_edge(wpos.xz * scale + warp);
	}
	if (w.x > 0.01) {
		v += w.x * vfx_voronoi_edge(wpos.zy * scale + warp);
	}
	if (w.z > 0.01) {
		v += w.z * vfx_voronoi_edge(wpos.xy * scale + warp);
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_patch_size = max(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);

	if (mode < 0.5) {
		// Mode 0: Seamless world-space molten lava scorch ribbon (small impact marks keep local detail).
		bool use_world = v_patch_size >= 0.8;
		float edge_noise = use_world
			? _triplanar_fbm(v_world_pos, v_world_normal, 1.35)
			: vfx_fbm(p * 3.0 + vec2(pulse_phase * 0.17, -pulse_phase * 0.13));
		float warped_r = r + (edge_noise - 0.5) * 0.34;
		float char_mask = smoothstep(0.95, 0.28, warped_r);
		char_mask *= char_mask;

		// Dual-scale world-space Voronoi fissures so chained segments fuse into one lava ribbon
		vec2 warp = vec2(edge_noise * 0.42, (1.0 - edge_noise) * 0.36);
		float v_main = use_world
			? _triplanar_voronoi(v_world_pos, v_world_normal, 1.65, warp)
			: vfx_voronoi_edge(p * 3.6 + warp + vec2(pulse_phase * 0.11));
		float v_fine = use_world
			? _triplanar_voronoi(v_world_pos, v_world_normal, 3.4, -warp * 0.65)
			: vfx_voronoi_edge(p * 6.8 - warp * 0.65);

		float radial_core = smoothstep(0.90, 0.14, warped_r);
		float main_crack = (1.0 - smoothstep(0.0, 0.17, v_main)) * radial_core;
		float fine_crack = (1.0 - smoothstep(0.0, 0.11, v_fine)) * smoothstep(0.84, 0.22, warped_r) * 0.58;
		float magma_bed = (1.0 - smoothstep(0.0, 0.34, v_main)) * smoothstep(0.76, 0.06, warped_r) * 0.48;
		float crack_mask = clamp(max(main_crack, fine_crack) + magma_bed * 0.45, 0.0, 1.0);

		float wave_coord = use_world
			? (v_world_pos.x * 2.4 - v_world_pos.z * 2.1 + v_world_pos.y * 1.5)
			: (p.x * 5.0 - p.y * 4.5);
		float heat_wave = 0.78 + 0.22 * sin(TIME * 3.8 + wave_coord);
		float cool = pow(clamp(life_ratio, 0.0, 1.0), 0.78);
		float fade_out = smoothstep(0.0, 0.22, life_ratio);
		float ember_heat = clamp((main_crack * 1.05 + fine_crack * 0.55 + magma_bed * 0.42)
			* (0.48 + 0.52 * radial_core) * heat_wave * cool, 0.0, 1.0);

		vec3 ember_rgb = vfx_hdr_ramp(ember_heat, outer_ember.rgb, mid_ember.rgb, core_ember.rgb, hdr_peak);
		vec3 warm_char = char_color.rgb + outer_ember.rgb * (0.10 * radial_core * cool);
		vec3 final_rgb = mix(warm_char, ember_rgb, clamp(ember_heat * 1.65, 0.0, 1.0));

		float alpha = clamp((char_mask * 0.62 + crack_mask * 0.72 * (0.35 + 0.65 * cool)) * fade_out, 0.0, 0.94);
		ALBEDO = final_rgb;
		ALPHA = alpha;
	} else {
		// Mode 1: Crystal Casing Mine holographic ground radar & pulse perimeter ring
		float n = vfx_fbm(vec2(cos(ang) * 3.0, sin(ang) * 3.0 + TIME * 0.6));
		// Outer tactical segmented perimeter ring
		float outer_ring = exp(-pow((r - 0.90) / 0.024, 2.0));
		float ticks = smoothstep(0.25, 0.75, sin(ang * 12.0 + TIME * 0.8));
		// Expanding sonar pulse wave
		float pulse_r = fract(TIME * 0.75 + pulse_phase * 0.1);
		float sonar_ring = exp(-pow((r - mix(0.14, 0.90, pulse_r)) / 0.032, 2.0)) * (1.0 - pulse_r);
		// Rotating subtle scan sweep sector
		float sweep_ang = mod(ang - TIME * 2.4, 6.2831853);
		float sweep = smoothstep(1.25, 0.0, sweep_ang) * smoothstep(0.91, 0.14, r) * smoothstep(0.08, 0.22, r) * 0.24;

		float energy = (outer_ring * (0.55 + 0.45 * ticks) + sonar_ring * 0.95 + sweep) * (0.35 + 0.65 * armed_amount);
		float heat = clamp(sonar_ring * 0.85 + outer_ring * 0.55, 0.0, 1.0);
		vec3 col = vfx_hdr_ramp(heat, outer_ember.rgb, mid_ember.rgb, core_ember.rgb, hdr_peak * 0.65);
		col += prism_accent.rgb * outer_ring * (1.0 - ticks) * 1.1;

		float alpha = clamp(energy * (0.85 + 0.15 * n) * smoothstep(1.0, 0.93, r), 0.0, 0.92);
		ALBEDO = col;
		ALPHA = alpha;
	}
}
