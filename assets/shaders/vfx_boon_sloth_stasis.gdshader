shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// 3A: OW2-Grade Hexagonal Faceted Transparent Crystal Shield & Chrono Wave Shader.
// Strictly zero grey/orange solid interior fill: dome center stays crystal-clear
// (alpha <= 0.04) while boundaries are defined by:
//   1) Razor-thin HDR hexagonal crystal lattice edges
//   2) Tight AgX white-gold Fresnel silhouette rim
//   3) Reverse-Z vfx_intersection_rim() glowing floor/pillar contact seam
//   4) Sparse slow-drifting golden crystal dust motes

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float mode_dome : hint_range(0.0, 1.0) = 0.0;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform vec4 amber_deep : source_color = vec4(0.10, 0.055, 0.018, 1.0);
uniform vec4 amber_gold : source_color = vec4(0.98, 0.68, 0.16, 1.0);
uniform vec4 glint_color : source_color = vec4(1.0, 0.96, 0.80, 1.0);
uniform float intensity : hint_range(0.0, 3.5) = 1.25;
uniform float soft_distance : hint_range(0.0, 1.5) = 0.18;
uniform float intersection_width : hint_range(0.0, 1.5) = 0.44;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float t = TIME * 0.42 + time_offset;

	if (mode_dome < 0.5) {
		// GROUND TIME-LAG WAVE DISC: dark bronze ink trough + razor chrono-dial ticks + depth seam
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		if (r >= 0.88) {
			discard;
		}
		float edge_kill = pow(smoothstep(0.88, 0.64, r), 1.55);
		vec2 dir = r > 1e-4 ? (p / r) : vec2(1.0, 0.0);
		float ang = atan(dir.y, dir.x);

		float wave_r = mix(0.14, 0.78, progress);
		float warp = vfx_fbm3(dir * 3.5 + vec2(t * 0.3, -t * 0.2));
		float r_w = r + (warp - 0.5) * 0.038;

		float main_wave = exp(-pow((r_w - wave_r) / 0.052, 2.0));
		float trough_band = exp(-pow((r_w - (wave_r - 0.075)) / 0.065, 2.0));
		float inner_ring = exp(-pow((r_w - wave_r * 0.80) / 0.013, 2.0));
		float major_tick = smoothstep(0.92, 0.99, cos(ang * 12.0 + t * 0.35));
		float minor_tick = smoothstep(0.88, 0.98, cos(ang * 60.0 - t * 0.25)) * 0.45;
		float tick_band = exp(-pow((r_w - wave_r * 0.89) / 0.040, 2.0)) * (major_tick + minor_tick);

		vec2 dust_cell = vfx_voronoi_caustics(p * 12.0 + vec2(t * 0.14, -t * 0.10), t * 0.35);
		float motes = smoothstep(0.12, 0.025, dust_cell.y) * smoothstep(wave_r + 0.02, wave_r - 0.20, r);

		float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, min(soft_distance, 0.05));
		float contact_rim = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, min(intersection_width, 0.16), 1.65);

		float heat = clamp(main_wave * 0.92 + inner_ring * 0.65 + tick_band * 0.72 + contact_rim * 0.95, 0.0, 1.0);
		vec3 thermal = vfx_thermal_shift_ramp(
			heat,
			amber_deep.rgb * 0.35,
			amber_gold.rgb * 0.72,
			amber_gold.rgb,
			glint_color.rgb,
			mix(2.6, 3.3, style_mode)
		);
		vec3 prism = vfx_prism_spectrum(r * 1.5 + ang * 0.159 - t * 0.4);
		vec3 ink_anchor = amber_deep.rgb * 0.20;
		vec3 ba_col = mix(ink_anchor, thermal, clamp(heat * 1.15 + motes * 0.85, 0.0, 1.0))
			+ glint_color.rgb * (motes * 1.85 + main_wave * major_tick * 1.1 + contact_rim * 1.45);
		vec3 bb_col = mix(ba_col, ba_col * 0.72 + prism * (main_wave * 1.4 + tick_band * 1.2 + contact_rim * 1.2), 0.45);

		ALBEDO = mix(ba_col, bb_col, style_mode) * intensity;
		float a = clamp(trough_band * 0.24 + main_wave * 0.82 + inner_ring * 0.72 + tick_band * 0.68 + motes * 0.78 + contact_rim * 0.88, 0.0, 0.92);
		ALPHA = a * fade * edge_kill * max(depth_soft, contact_rim * 0.85);
		if (ALPHA < 0.008) {
			discard;
		}
	} else {
		// 3A STASIS DOME: OW2 Hard-Faceted Transparent Hexagonal Crystal Shield
		vec3 ndir = normalize(local_pos + vec3(1e-5));
		float az = atan(ndir.z, ndir.x);
		float el = ndir.y;

		float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
		float fres_rim = pow(1.0 - ndv, mix(3.4, 2.7, style_mode));
		float fres_crest = pow(1.0 - ndv, 6.2);

		// Crisp thin hexagonal crystal lattice (bright on grazing silhouette & intersection seam)
		vec2 hex = vfx_hex_grid(vec2(az * 4.4, el * 6.8 - t * 0.16));
		float hex_edge = 1.0 - smoothstep(0.010, 0.046, hex.x);
		float hex_inner_glint = (1.0 - smoothstep(0.040, 0.078, hex.x)) * 0.35;
		float cell_twinkle = 0.68 + 0.32 * sin(t * 2.2 + hex.y * VFX_TAU);

		// Equatorial astrolabe hairline + 24 micro clock ticks
		float eq_band = exp(-pow((el - 0.10) / 0.022, 2.0));
		float ticks = smoothstep(0.90, 0.99, cos(az * 24.0 + t * 0.35));
		float eq_detail = eq_band * (0.45 + 0.85 * ticks);

		// Slow suspended golden crystal dust motes (crisp pinpoint stars, zero haze)
		vec2 dust_cell = vfx_voronoi_caustics(vec2(az * 7.5, el * 9.5 - t * 0.28), t * 0.45);
		float dust_mote = smoothstep(0.075, 0.015, dust_cell.y) * smoothstep(0.04, 0.35, el + 0.25);

		// Reverse-Z pillar & floor glowing intersection contact seam (eliminates hard clipping!)
		float contact_rim = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, intersection_width, 1.25);
		float contact_core = vfx_intersection_rim(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, intersection_width * 0.38, 1.65);
		float depth_soft = vfx_depth_soft(depth_tex, SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, soft_distance * 0.45);

		// Keep dome interior crystal-clear: hex lines stay whisper-faint at center and surge at rim/contact
		float rim_gate = clamp(pow(fres_rim, 0.62) * 1.25 + contact_rim * 1.65 + eq_band * 0.55, 0.0, 1.0);
		float hex_vis = (hex_edge * (0.04 + 0.96 * rim_gate) + hex_inner_glint * rim_gate) * cell_twinkle;

		// Soft bottom fade only where there is no strong intersection seam
		float ground_skirt = smoothstep(-0.32, -0.02, el);
		float silhouette_mask = max(ground_skirt, contact_rim);

		// Thermal gold-to-white-hot HDR ramp for AgX highlight rolloff (no muddy solid fill!)
		float energy_field = clamp(
			fres_rim * 0.78
			+ fres_crest * 0.85
			+ hex_vis * 0.72
			+ contact_rim * 1.05
			+ contact_core * 0.95
			+ eq_detail * 0.58
			+ dust_mote * 0.90,
			0.0, 1.0
		);
		vec3 shield_col = vfx_thermal_shift_ramp(
			energy_field,
			amber_deep.rgb * 0.45,
			amber_gold.rgb * 0.85,
			amber_gold.rgb * 1.12,
			glint_color.rgb,
			mix(4.2, 5.0, style_mode)
		);
		vec3 prism = vfx_prism_spectrum(az * 0.318 + el * 1.4 - t * 0.35);
		vec3 bb_col = mix(shield_col, shield_col * 0.78 + prism * (fres_rim * 1.6 + contact_rim * 1.8 + hex_vis * 1.1), 0.42);
		vec3 final_col = mix(shield_col, bb_col, style_mode) * intensity;

		// Interior center alpha strictly <= 0.035 (crystal clear, zero plastic shell!)
		float interior_veil = 0.018 * (0.5 + 0.5 * hex_inner_glint) * ground_skirt;
		float boundary_alpha = fres_rim * 0.78 + fres_crest * 0.42 + hex_vis * 0.74
			+ contact_rim * 0.92 + contact_core * 0.45 + eq_detail * 0.52 + dust_mote * 0.82;
		float a = clamp(interior_veil + boundary_alpha, 0.0, 0.96);

		ALBEDO = final_col;
		ALPHA = a * fade * silhouette_mask * max(depth_soft, contact_rim * 0.95);
		if (ALPHA < 0.005) {
			discard;
		}
	}
}
